#!/usr/bin/env python3
# .config/43pr/bin/theme.py
"""43PR theme controller: presets + Matugen -> one semantic palette -> app files."""
import argparse, colorsys, fcntl, json, os, re, shutil, subprocess, sys, tempfile, tomllib
from contextlib import contextmanager
from datetime import datetime
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import runpy

HOME = Path.home()
CFG = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config"))
CACHE = Path(os.environ.get("XDG_CACHE_HOME", HOME / ".cache")) / "43pr"
STATE_DIR = Path(os.environ.get("XDG_STATE_HOME", HOME / ".local/state")) / "43pr"
ROOT = CFG / "43pr"
THEMES = ROOT / "themes"
TARGETS = ROOT / "targets.toml"
MATUGEN_CFG = CFG / "matugen" / "config.toml"
MATUGEN_OUT = CACHE / "matugen" / "semantic.json"
PALETTE = CACHE / "palette.json"
STATE = STATE_DIR / "state.json"

# GTK theme names used when syncing light/dark.
#   "auto" -> "Adwaita-dark" for dark if that theme is installed (Arch: the
#             gnome-themes-extra package), otherwise plain "Adwaita" (dark is then
#             a variant set via gtk-application-prefer-dark-theme in settings.ini).
#   None   -> leave gtk-theme untouched.
# Or put your own theme names here.
GTK_THEME_DARK = "auto"
GTK_THEME_LIGHT = "Adwaita"

# Generated folder-icon theme: a thin overlay on Papirus holding only recolored
# folder icons (see generate_icons). theme.py switches icon-theme itself.
# Two names, alternated on every run: GTK only reloads icons on a real name change.
ICON_NAMES = ("43pr-icons-a", "43pr-icons-b")
ICON_ROOT = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share")) / "icons"
ICON_BASE_DARK = "Papirus-Dark"
ICON_BASE_LIGHT = "Papirus-Light"
ICON_ACCENT_KEYS = ("accent", "primary", "gtk_accent")   # first key present in the palette wins
GTK_RELOAD = HOME / ".config/hypr/scripts/gtk-reload.sh"

HEX = re.compile(r"^#[0-9a-fA-F]{6}$")
NAME = re.compile(r"^[A-Za-z0-9._-]+$")
TOKEN = re.compile(r"\{\{\s*([A-Za-z0-9_]+)((?:\s*\|\s*[a-z0-9]+(?:=-?[0-9a-fA-Fx.]+)?)*)\s*\}\}")
IMG_EXT = {".png", ".jpg", ".jpeg", ".webp", ".gif", ".bmp"}


def die(msg):
    print(f"theme: {msg}", file=sys.stderr)
    sys.exit(1)


def warn(msg):
    print(f"theme: warning: {msg}", file=sys.stderr)


def atomic_write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(f".{path.name}.43pr-tmp")
    tmp.write_text(text)
    os.replace(tmp, path)


def sync_sddm_palette(colors):
    shared = Path("/var/lib/43pr-sddm")
    if not shared.is_dir() or not os.access(shared, os.W_OK):
        return
    roles = {
        "qs_accent": ("DateTextColor", "TimeTextColor", "HeaderTextColor", "UserIconColor",
                      "PasswordIconColor", "SystemButtonsIconsColor", "SessionButtonTextColor",
                      "VirtualKeyboardButtonTextColor", "LoginButtonBackgroundColor",
                      "HighlightBackgroundColor", "HighlightBorderColor", "DropdownSelectedBackgroundColor"),
        "qs_bg": ("BackgroundColor", "DimBackgroundColor", "LoginButtonTextColor", "HighlightTextColor"),
        "qs_bg_panel": ("FormBackgroundColor", "LoginFieldBackgroundColor", "PasswordFieldBackgroundColor",
                        "DropdownBackgroundColor"),
        "qs_text": ("LoginFieldTextColor", "PasswordFieldTextColor", "DropdownTextColor"),
        "qs_text_dim": ("PlaceholderTextColor",),
        "qs_accent2": ("HoverUserIconColor", "HoverPasswordIconColor", "HoverSystemButtonsIconsColor",
                       "HoverSessionButtonTextColor", "HoverVirtualKeyboardButtonTextColor"),
        "qs_danger": ("WarningColor",),
    }
    values = [f'Font="{colors["ui_font"]}"'] + [f'{key}="{colors[role]}"' for role, keys in roles.items() for key in keys]
    output = shared / "palette.conf"
    try:
        atomic_write(output, "[General]\n" + "\n".join(values) + "\n")
        output.chmod(0o644)
    except OSError as error:
        warn(f"SDDM palette: {error}")


@contextmanager
def lock():
    CACHE.mkdir(parents=True, exist_ok=True)
    with open(CACHE / "lock", "w") as f:
        fcntl.flock(f, fcntl.LOCK_EX)   # serialises rapid wallpaper changes
        yield


def load_toml(p):
    with open(p, "rb") as f:
        return tomllib.load(f)


def load_state():
    try:
        return json.loads(STATE.read_text())
    except Exception:
        return {}


def save_state(st):
    atomic_write(STATE, json.dumps(st, indent=2))


def current_mode():
    return os.environ.get("MATUGEN_MODE") or load_state().get("mode_appearance", "dark")


# ---------- GTK / portal sync ----------

def set_ini_key(path, key, value):
    """Set key=value under [Settings] in a GTK settings.ini, creating it if needed."""
    text = path.read_text() if path.is_file() else "[Settings]\n"
    line = f"{key}={value}"
    if re.search(rf"(?m)^{re.escape(key)}=.*$", text):
        text = re.sub(rf"(?m)^{re.escape(key)}=.*$", line, text)
    elif re.search(r"(?m)^\[Settings\]\s*$", text):
        text = re.sub(r"(?m)^\[Settings\]\s*$", f"[Settings]\n{line}", text, count=1)
    else:
        text = text.rstrip("\n") + f"\n[Settings]\n{line}\n"
    atomic_write(path, text)


def sync_gtk_ini(dark):
    """GTK3 ignores color-scheme; it follows prefer-dark-theme from settings.ini."""
    for d in ("gtk-3.0", "gtk-4.0"):
        try:
            set_ini_key(CFG / d / "settings.ini",
                        "gtk-application-prefer-dark-theme", int(dark))
        except Exception as e:
            warn(f"could not update {d}/settings.ini: {e}")


def gtk_theme_installed(name):
    """True if a GTK3 theme called `name` exists in the standard theme dirs."""
    data = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share"))
    dirs = [Path("/usr/share/themes"), Path("/usr/local/share/themes"),
            HOME / ".themes", data / "themes"]
    return any((d / name / "gtk-3.0").is_dir() for d in dirs)


def resolve_gtk_theme(dark):
    name = GTK_THEME_DARK if dark else GTK_THEME_LIGHT
    if name == "auto":
        return "Adwaita-dark" if dark and gtk_theme_installed("Adwaita-dark") else "Adwaita"
    return name


def set_gtk_color_scheme(value):
    """Sync GTK/libadwaita/portal color-scheme with our appearance mode.
    Never raises; failures only produce warnings."""
    if not load_state().get("sync_app_scheme", True):
        return
    sync_gtk_ini(value == "dark")
    if not shutil.which("gsettings"):
        warn("gsettings not found; skipping GTK color-scheme sync")
        return
    dark = value == "dark"
    settings = [("color-scheme", "prefer-dark" if dark else "prefer-light")]
    gtk_theme = resolve_gtk_theme(dark)
    if gtk_theme:
        settings.append(("gtk-theme", gtk_theme))
    for key, val in settings:
        try:
            r = subprocess.run(
                ["gsettings", "set", "org.gnome.desktop.interface", key, val],
                stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=5)
            if r.returncode != 0:
                warn(f"gsettings {key} failed: {r.stderr.strip()}")
        except Exception as e:
            warn(f"gsettings {key} failed: {e}")


def palette_appearance(pal, hint=None):
    """'light' or 'dark' for a palette. A preset may set appearance = "light"|"dark";
    otherwise it's inferred from the background color's luminance."""
    if hint in ("dark", "light"):
        return hint
    h = (pal.get("gtk_bg") or pal.get("bg") or "#000000").lstrip("#")[:6]
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    lum = 0.2126 * r + 0.7152 * g + 0.0722 * b
    return "light" if lum > 0.5 else "dark"


def sync_appearance(st, pal, hint=None):
    """Record the effective appearance in state and sync GTK to it."""
    mode = scheduled_mode() if st.get("automatic_mode") else palette_appearance(pal, hint)
    st["mode_appearance"] = mode
    set_gtk_color_scheme("dark" if desktop_style_palette({}) else mode)
    return mode


# ---------- palettes ----------

def merged(colors):
    """Overlay onto default so presets/matugen may omit keys."""
    base = dict(load_toml(THEMES / "default.toml")["colors"])
    base.update(colors)
    bad = {k: v for k, v in base.items() if not (isinstance(v, str) and HEX.match(v))}
    if bad:
        raise ValueError(f"invalid colors: {bad}")
    return {k: v.lower() for k, v in base.items()}


def preset_path(name):
    if name == "43pr-default":
        name = "default"
    if not NAME.match(name):
        die(f"invalid preset name: {name!r}")
    p = THEMES / f"{name}.toml"
    if not p.is_file():
        die(f"no such preset: {name} (looked in {THEMES})")
    return p


def preset_palette(name):
    return merged(load_toml(preset_path(name)).get("colors", {}))


# ---------- scheme-type auto-selection ----------

def _find_hex(node, keys=("primary", "source_color", "seed")):
    """Best-effort search for a seed hex color in matugen's dry-run JSON,
    whose exact shape isn't guaranteed across versions/flags."""
    if isinstance(node, str) and HEX.match(node):
        return node
    if isinstance(node, dict):
        for k in keys:
            if k in node:
                found = _find_hex(node[k], keys)
                if found:
                    return found
        for v in node.values():
            found = _find_hex(v, keys)
            if found:
                return found
    return None


def pick_scheme_type(hexcolor, low_sat_threshold=0.12):
    r, g, b = (int(hexcolor.lstrip("#")[i:i + 2], 16) / 255 for i in (0, 2, 4))
    _, _, s = colorsys.rgb_to_hls(r, g, b)
    return "scheme-neutral" if s < low_sat_threshold else "scheme-tonal-spot"


def wallpaper_is_grayscale(path):
    try:
        sample = subprocess.check_output(
            ["magick", f"{path}[0]", "-thumbnail", "96x96", "-colorspace", "sRGB",
             "-background", "black", "-alpha", "remove", "-depth", "8", "rgb:-"],
            stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=5)
    except (OSError, subprocess.SubprocessError):
        return False
    pixels = len(sample) // 3
    colored = sum(max(rgb) - min(rgb) > 12
                  for rgb in zip(sample[::3], sample[1::3], sample[2::3]))
    return pixels > 0 and colored / pixels < 0.01


def probe_wallpaper(path):
    """Never raises; falls back to scheme-tonal-spot on any failure."""
    try:
        probe = subprocess.run(
            ["matugen", "image", str(path), "--source-color-index", "0",
             "--dry-run", "--json", "hex", "-q"],
            stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=30)
        data = json.loads(probe.stdout)
        seed = _find_hex(data.get("colors", {}).get("source_color"))
        if seed:
            scheme = pick_scheme_type(seed)
            # Matugen substitutes its default blue when it finds no usable seed.
            if (seed.lower() == "#4285f4" or scheme == "scheme-neutral") and wallpaper_is_grayscale(path):
                return "#808080", "scheme-monochrome"
            return seed, scheme
        warn("could not find a seed color in matugen's dry-run output; using scheme-tonal-spot")
    except Exception as e:
        warn(f"scheme-type probe failed ({e}); using scheme-tonal-spot")
    return None, "scheme-tonal-spot"


# ---------- matugen ----------

def from_wallpaper(path):
    if not shutil.which("matugen"):
        raise RuntimeError("matugen is not installed")

    override = os.environ.get("MATUGEN_TYPE") or load_state().get("wallpaper_scheme")
    seed, scheme_type = probe_wallpaper(path) if not override else (None, override)

    MATUGEN_OUT.parent.mkdir(parents=True, exist_ok=True)
    MATUGEN_OUT.unlink(missing_ok=True)   # never trust a stale file
    source = ["color", "hex", seed] if seed else ["image", str(path), "--source-color-index", "0"]
    cmd = ["matugen", *source, "-c", str(MATUGEN_CFG), "-m", current_mode(),
           "-t", scheme_type, "-q"]
    r = subprocess.run(cmd, stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=60)
    if r.returncode != 0:
        raise RuntimeError(f"matugen failed: {(r.stderr or r.stdout).strip()}")
    if not MATUGEN_OUT.is_file():
        raise RuntimeError(f"matugen produced no {MATUGEN_OUT}")
    wallpaper_link = CFG / "hypr" / "current_wallpaper"
    if wallpaper_link.is_symlink() or not wallpaper_link.exists():
        wallpaper_link.parent.mkdir(parents=True, exist_ok=True)
        with tempfile.TemporaryDirectory(dir=wallpaper_link.parent) as directory:
            replacement = Path(directory) / wallpaper_link.name
            replacement.symlink_to(path)
            replacement.replace(wallpaper_link)
    return merged(json.loads(MATUGEN_OUT.read_text()))


# ---------- folder icons + live GTK reload ----------

HEX6 = re.compile(r"#[0-9a-fA-F]{6}\b")


def _hex_hls(c):
    h = c.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
    return colorsys.rgb_to_hls(r, g, b)


def _hls_hex(h, l, s):
    r, g, b = colorsys.hls_to_rgb(h % 1.0, min(1.0, max(0.0, l)), min(1.0, max(0.0, s)))
    return "#%02x%02x%02x" % (round(r * 255), round(g * 255), round(b * 255))


def icon_base_dir(dark):
    data = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share"))
    roots = [data / "icons", HOME / ".icons", Path("/usr/local/share/icons"), Path("/usr/share/icons")]
    for name in (ICON_BASE_DARK if dark else ICON_BASE_LIGHT, "Papirus"):
        for root in roots:
            if (root / name / "index.theme").is_file():
                return root / name
    return None


def gsettings_get(key):
    if not shutil.which("gsettings"):
        return ""
    try:
        r = subprocess.run(["gsettings", "get", "org.gnome.desktop.interface", key],
                           stdin=subprocess.DEVNULL, capture_output=True, text=True, timeout=5)
        return r.stdout.strip().strip("'")
    except Exception:
        return ""


def set_icon_theme(name):
    """Point gsettings and both settings.ini files at the freshly generated theme."""
    for d in ("gtk-3.0", "gtk-4.0"):
        try:
            set_ini_key(CFG / d / "settings.ini", "gtk-icon-theme-name", name)
        except Exception as e:
            warn(f"could not update {d}/settings.ini: {e}")
    if shutil.which("gsettings"):
        try:
            subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "icon-theme", name],
                           stdin=subprocess.DEVNULL, capture_output=True, timeout=5)
        except Exception as e:
            warn(f"gsettings icon-theme failed: {e}")


def generate_icons(pal, dark):
    """Write the inactive ICON_NAMES theme: Papirus' folder-blue* icons recolored to the palette accent.
    Hue is replaced, saturation/lightness are scaled relative to the icon's main
    blue, so shading and the neutral highlights survive. The system theme is
    only read, never modified."""
    accent = next((pal[k] for k in ICON_ACCENT_KEYS if k in pal), None)
    if not accent:
        warn(f"no accent key found in palette (tried {ICON_ACCENT_KEYS}); folder icons unchanged")
        return 0
    base = icon_base_dir(dark)
    if not base:
        warn("Papirus icon theme not found; folder icons unchanged")
        return 0
    places = sorted(d for d in base.glob("*/places")
                    if d.is_dir() and re.fullmatch(r"\d+x\d+", d.parent.name))
    sources = {f: f.read_text() for d in places for f in d.glob("folder-blue*.svg")
               if f.is_file() and not f.is_symlink()}
    counts = {}
    for text in sources.values():
        for c in HEX6.findall(text):
            counts[c.lower()] = counts.get(c.lower(), 0) + 1
    sat = [(n, c) for c, n in counts.items() if _hex_hls(c)[2] > 0.3]
    if not sat:
        warn(f"no folder-blue*.svg with saturated colors under {base}; folder icons unchanged")
        return 0
    _, ref_l, ref_s = _hex_hls(max(sat)[1])      # the icon's main blue
    ah, al, a_s = _hex_hls(accent)

    def recolor(m):
        h, l, s = _hex_hls(m.group(0))
        w = min(1.0, s / ref_s)                  # 0 for greys/whites, 1 for the main blue
        return _hls_hex(ah if s > 0.05 else h, l + (al - ref_l) * w, s * a_s / ref_s)

    active = gsettings_get("icon-theme")          # write the one that is NOT in use
    name = ICON_NAMES[1] if active == ICON_NAMES[0] else ICON_NAMES[0]
    dest = ICON_ROOT / name
    tmp = ICON_ROOT / (name + ".43pr-tmp")
    shutil.rmtree(tmp, ignore_errors=True)
    written, dirs = 0, []
    for d in places:
        rel = d.relative_to(base).as_posix()
        out = tmp / rel
        out.mkdir(parents=True)
        for f in d.iterdir():
            if not f.name.startswith("folder-blue") and not f.is_symlink():
                continue
            if f.is_symlink():                    # folder.svg -> folder-blue.svg etc.
                target = os.readlink(f)
                if "/" not in target and target.startswith("folder-blue"):
                    os.symlink(target, out / f.name)
                    written += 1
            elif f in sources:
                (out / f.name).write_text(HEX6.sub(recolor, sources[f]))
                written += 1
        dirs.append(rel)
    index = ["[Icon Theme]", f"Name={name}", "Comment=Generated by 43pr theme.py",
             f"Inherits={base.name}", "Directories=" + ",".join(dirs), ""]
    for rel in dirs:
        index += [f"[{rel}]", f"Size={rel.split('x')[0]}", "Context=Places", "Type=Fixed", ""]
    (tmp / "index.theme").write_text("\n".join(index))
    shutil.rmtree(dest, ignore_errors=True)
    os.replace(tmp, dest)
    if shutil.which("gtk-update-icon-cache"):
        subprocess.run(["gtk-update-icon-cache", "-q", "-f", "-t", str(dest)],
                       stdin=subprocess.DEVNULL, capture_output=True, timeout=30)
    set_icon_theme(name)
    return written


def reload_gtk(dark=None):
    """Make running GTK apps (Thunar...) re-read CSS and icons. Never raises.

    Must be called AFTER all gsettings/settings.ini syncing is finished, and the
    intended gtk-theme is passed to the script explicitly so it never has to
    guess it from (possibly half-toggled) live state."""
    if not GTK_RELOAD.is_file():
        return
    cmd = ["bash", str(GTK_RELOAD)]
    if desktop_style_palette({}):
        dark = True
    if dark is None:
        dark = load_state().get("mode_appearance", "dark") == "dark"
    theme = resolve_gtk_theme(dark)
    if theme:
        cmd.append(theme)
    try:
        subprocess.run(cmd, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=15)
    except Exception as e:
        warn(f"gtk reload failed: {e}")

def border_alpha_hex():
    """Hyprland border opacity (0..1) from the hub slider, as two hex digits."""
    raw = os.environ.get("BORDER_OPACITY")
    if raw is None:
        try:
            hub = CFG / "quickshell" / "state" / "hub.json"
            raw = json.loads(hub.read_text()).get("borderOpacity")
        except Exception:
            raw = None
    try:
        o = max(0.0, min(1.0, float(raw)))
    except (TypeError, ValueError):
        o = 1.0
    return format(round(o * 255), "02x")

# ---------- rendering ----------

def render(text, pal, where):
    def sub(m):
        key, chain = m.group(1), m.group(2)
        if key not in pal:
            raise ValueError(f"{where}: unknown color '{key}'")
        v = pal[key]
        for f in (x.strip() for x in chain.split("|") if x.strip()):
            fname, _, arg = f.partition("=")
            if fname == "strip":
                v = v.lstrip("#")
            elif fname == "alpha" and arg:
                v = v.lstrip("#")[:6]
                v = "#" + v + arg.lower()
            elif fname == "rofialpha":
                try:
                    colors = (CFG / "rofi" / "colors.rasi").read_text()
                except OSError:
                    colors = ""
                previous = re.search(r"^\s*bg:\s*#[0-9a-f]{6}([0-9a-f]{2})\s*;", colors, re.I | re.M)
                v = "#" + v.lstrip("#")[:6] + (previous[1] if previous else "b3")
            elif fname == "borderalpha":
                v = "#" + v.lstrip("#")[:6] + border_alpha_hex()
            elif fname == "accenttone" and arg:
                hue, lightness, saturation = _hex_hls(v)
                # Neutral Matugen accents can still carry a faint hue.
                chroma = (1 - abs(2 * lightness - 1)) * saturation
                tone = max(0, min(1, lightness + float(arg)))
                v = _hls_hex(hue, tone, saturation if chroma > 0.09 else 0)
            elif fname == "rgb":
                h = v.lstrip("#")[:6]
                v = ", ".join(str(int(h[i:i + 2], 16)) for i in (0, 2, 4))
            elif fname == "rgba" and arg:
                h = v.lstrip("#")[:6]
                r, g, b = (int(h[i:i + 2], 16) for i in (0, 2, 4))
                v = f"{r}, {g}, {b}, {arg}"
            elif fname == "hex8" and arg:
                v = v.lstrip("#")[:6] + arg.lower()
            else:
                raise ValueError(f"{where}: bad filter '{f}'")
        return v
    result = TOKEN.sub(sub, text)
    leftover = re.search(r"\{\{.*?\}\}", result)
    if leftover:
        raise ValueError(f"{where}: malformed template token: {leftover.group(0)}")
    return result


def application_surfaces(pal):
    """Blend the current accent into app surfaces without changing the source palette."""
    accent = bytes.fromhex(pal["qs_accent"].lstrip("#"))
    surfaces = {}
    for key, role, strength in (
        ("app_bg", "qs_bg", 0.09),
        ("app_panel", "qs_bg_panel", 0.11),
        ("app_card", "qs_bg_card", 0.12),
        ("app_gtk_bg", "gtk_bg", 0.09),
    ):
        rgb = bytes.fromhex(pal[role].lstrip("#"))
        surfaces[key] = pal.get(key) or "#" + bytes(
            round(base + (tint - base) * strength)
            for base, tint in zip(rgb, accent)
        ).hex()
    return surfaces


def terminal_wallpaper_accent():
    """Generate an accent without touching the normal desktop wallpaper or palette."""
    try:
        record = STATE_DIR / "terminal-wallpaper"
        name = record.read_text().rstrip("\n") if record.is_file() else "Halftone.png"
        if not name or Path(name).name != name:
            return None
        library = CFG / "hypr/wallpapers-terminal"
        image = library / name
        if not image.is_file() and not image.suffix:
            image = image.with_suffix(".png")
        if not image.is_file() or image.suffix.lower() not in IMG_EXT:
            return None
        override = os.environ.get("MATUGEN_TYPE") or load_state().get("wallpaper_scheme")
        seed, scheme = (None, override) if override else probe_wallpaper(image)
        source = ["color", "hex", seed] if seed else ["image", str(image)]
        raw = subprocess.check_output(
            ["matugen", *source, "-m", "dark", "-t", scheme, "--dry-run", "--json", "hex", "-q"],
            stdin=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=10,
        )
        accent = json.loads(raw)["colors"]["primary"]["dark"]["color"]
        return accent if HEX.fullmatch(accent) else None
    except (OSError, ValueError, TypeError, KeyError, subprocess.SubprocessError):
        return None


def desktop_style_palette(base):
    """Resolve Terminal's colors without replacing the saved wallpaper palette."""
    try:
        hub = json.loads((CFG / "quickshell/state/hub.json").read_text())
    except (OSError, ValueError):
        return base
    if hub.get("themeType") == "sekai" and base:
        dark = palette_appearance(base) == "dark"
        def tint(color, anchor, weight):
            a, b = bytes.fromhex(color[1:7]), bytes.fromhex(anchor[1:])
            return "#" + bytes(round(x * (1 - weight) + y * weight) for x, y in zip(a, b)).hex()

        anchors = ("#111822", "#1b2735", "#253648") if dark else ("#faf0e5", "#fff7ee", "#efdfd0")
        paper, panel, card = (tint(base[key], anchor, .48)
                              for key, anchor in zip(("qs_bg", "qs_bg_panel", "qs_bg_card"), anchors))
        palette = base.copy()
        roles = (
            (tint(base["qs_accent"], "#b5d8fa", .28) if dark else tint(base["qs_accent"], "#42647f", .25),
                "qs_accent accent border_strong border_accent cursor url"),
            (tint(base["qs_accent2"], "#eeaec1", .32) if dark else tint(base["qs_accent2"], "#98475e", .27),
                "qs_accent2"),
            (paper, "bg qs_bg gtk_bg app_bg app_gtk_bg"),
            (panel, "bg_panel qs_bg_panel app_panel"),
            (card, "bg_card qs_bg_card app_card bg_hover highlight selection_bg"),
            ("#0b1017" if dark else "#352827", "border qs_border qs_border_accent"),
        )
        for color, keys in roles:
            palette.update(dict.fromkeys(keys.split(), color))
        return palette
    if hub.get("themeType") != "terminal":
        return base

    options = hub.get("themeOverrides", {}).get("terminal", {})
    accents = {"graphite": "#eceff4", "mint": "#82e8be", "violet": "#c5a8ff",
               "amber": "#f1c47b", "ice": "#8cddf7"}
    accent = accents.get(options.get("accent"), base.get("qs_accent", accents["graphite"]))
    custom_accent = options.get("customAccent", "")
    if isinstance(custom_accent, str) and HEX.fullmatch(custom_accent):
        accent = custom_accent
    elif base and options.get("accent", "wallpaper") == "wallpaper":
        accent = terminal_wallpaper_accent() or accent
    rgb = bytes.fromhex(accent[1:])
    def terminal_surface(neutral, strength):
        return "#" + bytes(round(neutral + (channel - neutral) * strength)
                           for channel in rgb).hex()

    palette = base.copy()
    roles = [
        (terminal_surface(5, .012), "bg gtk_bg qs_bg term0 app_bg app_gtk_bg"),
        (terminal_surface(10, .028), "bg_panel qs_bg_panel app_panel"),
        (terminal_surface(15, .043), "bg_card qs_bg_card app_card"),
        (terminal_surface(20, .065), "bg_track qs_track_bg bg_hover"),
        ("#eceff4", "fg gtk_fg qs_text fg_soft term7 term15 selection_fg lock_font lock_time"),
        ("#989eaa", "fg_dim qs_text_dim fg_muted fg_dark"),
        ("#606672", "fg_faint qs_text_faint term8"),
        (terminal_surface(35, .20), "border qs_border border_accent qs_border_accent"),
        (terminal_surface(30, .26), "selection_bg highlight"),
        (accent, "accent qs_accent border_strong cursor url term4 term6 term12 lock_outline lock_check lock_date lock_media lock_password lock_layout wb_ws_active"),
        ("#a6b2c4", "qs_accent2 term14"),
        (("#101216" if (299 * rgb[0] + 587 * rgb[1] + 114 * rgb[2]) >= 128000 else "#f5f5f7"), "cursor_text"),
        ("#f39499", "danger qs_danger urgent lock_fail term1 term9 wb_critical"),
        ("#92cba0", "ok qs_ok term2 term10"),
        ("#e6bd80", "term3 term11"),
        ("#c4a6da", "term5 term13"),
    ]
    for color, keys in roles:
        palette.update(dict.fromkeys(keys.split(), color))
    return palette


def sync_desktop_fonts(family, weight):
    # Electron and other apps using generic families also follow the active mode.
    from xml.sax.saxutils import escape
    preferred = escape(family)
    aliases = "".join(
        f"""  <match target="pattern">
    <test name="family"><string>{generic}</string></test>
    <edit name="family" mode="prepend" binding="strong"><string>{preferred}</string></edit>
  </match>\n"""
        for generic in ("system", "sans-serif", "serif", "monospace")
    )
    if weight == 700:
        aliases += f"""  <match target="pattern">
    <test qual="first" name="family"><string>{preferred}</string></test>
    <test name="weight" compare="less"><const>bold</const></test>
    <edit name="weight" mode="assign"><const>bold</const></edit>
  </match>\n"""
        aliases += "".join(
            f"""  <match target="pattern">
    <test qual="first" name="family"><string>{first}</string></test>
    <test name="family"><string>{preferred}</string></test>
    <edit name="weight" mode="append"><const>bold</const></edit>
  </match>\n"""
            for first in (preferred, "PowerlineSymbols")
        )
    atomic_write(CFG / "fontconfig/conf.d/65-43pr-monocraft.conf",
                 '<?xml version="1.0"?>\n<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">\n'
                 + "<fontconfig>\n" + aliases + "</fontconfig>\n")

    if not (shutil.which("kwriteconfig6") and shutil.which("kreadconfig6")):
        return
    options = ["--file", str(CFG / "kdeglobals"), "--group", "General"]
    for key in ("font", "fixed", "menuFont", "smallestReadableFont", "toolBarFont"):
        previous = subprocess.run(["kreadconfig6", *options, "--key", key], capture_output=True,
                                  text=True, timeout=3, check=False).stdout.strip().split(",")
        if len(previous) < 5:
            previous = [family, "11", "-1", "5", str(weight), "0", "0", "0", "0", "0"]
        previous[0], previous[4] = family, str(weight)
        subprocess.run(["kwriteconfig6", *options, "--key", key, ",".join(previous)],
                       timeout=3, check=False)


def apply_palette(pal):
    """Render templates, regenerate icons, run reload hooks.
    NOTE: does not reload GTK; callers do that once, after GTK sync (reload_gtk)."""
    targets = load_toml(TARGETS) if TARGETS.exists() else {}
    CACHE.mkdir(parents=True, exist_ok=True)
    stage = Path(tempfile.mkdtemp(prefix=".stage-", dir=CACHE))
    hooks = []
    base = pal
    pal = desktop_style_palette(base)
    prefs = load_state()
    if prefs.get("pure_black") and palette_appearance(pal) == "dark":
        pal = pal | dict.fromkeys(("bg", "gtk_bg", "qs_bg", "term0", "app_bg", "app_gtk_bg"), "#000000")
    if prefs.get("standard_terminal_colors"):
        pal = pal | dict(zip(("term1", "term2", "term3", "term4", "term5", "term6",
                              "term9", "term10", "term11", "term12", "term13", "term14"),
                             ("#cc0000", "#4e9a06", "#c4a000", "#3465a4", "#75507b", "#06989a",
                              "#ef2929", "#8ae234", "#fce94f", "#729fcf", "#ad7fa8", "#34e2e2")))
    render_vars = {**pal, **application_surfaces(pal)}
    app_themes = runpy.run_path(str(Path(__file__).resolve().with_name("app_themes.py")))
    family, weight = app_themes["desktop_font"](CFG)
    render_vars.update(ui_font=family, ui_font_style="Bold" if weight == 700 else "Regular")
    try:
        staged = []
        for name, t in targets.items():           # 1. render everything first
            src, dst = Path(t["input"]).expanduser(), Path(t["output"]).expanduser()
            f = stage / name
            f.write_text(render(src.read_text(), render_vars, name))
            if name == "vivaldi":
                # Vivaldi caches its CSS-mod bundle per window. Keep preset
                # overrides exclusively in the stylesheet the live loader replaces.
                live = stage / "vivaldi-live"
                shutil.copyfile(f, live)
                with live.open("a") as output:
                    output.write(app_themes["vivaldi_chrome"](
                        CFG, pal["qs_accent"], pal["qs_accent2"]))
                staged.append((live, CACHE / "vivaldi-live.css"))
            staged.append((f, dst))
            if t.get("reload") and t["reload"] not in hooks:
                hooks.append(t["reload"])
        for f, dst in staged:                      # 2. only then replace files
            dst.parent.mkdir(parents=True, exist_ok=True)
            tmp = dst.with_name(f".{dst.name}.43pr-tmp")
            shutil.copyfile(f, tmp)
            os.replace(tmp, dst)
        atomic_write(PALETTE, json.dumps(base, indent=2))
        atomic_write(CACHE / "effective-palette.json", json.dumps(render_vars, indent=2))
        font_name = f"{family}{' Bold' if weight == 700 else ''} 11"
        for toolkit in ("gtk-3.0", "gtk-4.0"):
            set_ini_key(CFG / toolkit / "settings.ini", "gtk-font-name", font_name)
        if shutil.which("gsettings"):
            subprocess.run(["gsettings", "set", "org.gnome.desktop.interface", "font-name", font_name],
                           timeout=3, check=False)
        sync_desktop_fonts(family, weight)
        sync_sddm_palette(render_vars)
        queue_vivaldi_radius()
        asura_colors = CFG / "asura/colors.json"
        if asura_colors.is_file():
            try:
                current = json.loads(asura_colors.read_text())
                roles = {
                    "primary": "qs_accent", "secondary": "qs_accent2", "tertiary": "qs_accent2",
                    "on_primary": "qs_bg", "background": "qs_bg", "surface": "qs_bg",
                    "surfaceContainer": "qs_bg_panel", "surfaceContainerHigh": "qs_bg_card",
                    "surfaceContainerHighest": "qs_bg_card", "surfaceContainerLow": "qs_bg_panel",
                    "surfaceContainerLowest": "qs_bg", "surfaceVariant": "bg_hover",
                    "text": "qs_text", "textBright": "qs_text", "textSecondary": "qs_text_dim",
                    "border": "qs_border", "outline": "qs_border_accent",
                    "outlineVariant": "qs_border", "error": "qs_danger", "success": "qs_ok",
                }
                current.update({key: render_vars[role] for key, role in roles.items()})
                current["primarySlot"] = "primary"
                atomic_write(asura_colors, json.dumps(current, indent=2) + "\n")
            except (OSError, ValueError) as error:
                warn(f"ASURA palette: {error}")
    finally:
        shutil.rmtree(stage, ignore_errors=True)
    for h in hooks:                                # Reload core desktop consumers before rebuilding icons.
        try:
            command = [os.path.expanduser(arg) for arg in h]
            r = subprocess.run(command, stdin=subprocess.DEVNULL, capture_output=True, timeout=10)
            benign = bool(h) and Path(h[0]).name == "pkill" and r.returncode == 1  # no process matched
            if r.returncode != 0 and not benign:
                warn(f"reload {h} exited {r.returncode}")
        except Exception as e:
            warn(f"reload {h} failed: {e}")
    with ThreadPoolExecutor(max_workers=1) as executor:
        apps = executor.submit(app_themes["apply_app_themes"], CFG, render_vars,
                               atomic_write, warn, palette_appearance(render_vars) == "light")
        try:                                           # folder icons follow the accent
            generate_icons(pal, palette_appearance(pal) == "dark")
        except Exception as e:
            warn(f"icon theme generation failed: {e}")
        cursor_builder = Path(__file__).resolve().with_name("build-system-cursors.py")
        if (ICON_ROOT / "Genesis-Glass" / "manifest.hl").is_file() and cursor_builder.is_file():
            try:
                subprocess.run([sys.executable, str(cursor_builder), pal["qs_accent"]],
                               check=True, capture_output=True, timeout=10)
            except (OSError, subprocess.SubprocessError) as e:
                warn(f"cursor theme refresh failed: {e}")
        apps.result()
    # Only contact an existing browser after the new stylesheet is on disk.
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and shutil.which("qutebrowser"):
        try:
            clients = json.loads(subprocess.check_output(["hyprctl", "-j", "clients"], timeout=2))
            if any("qutebrowser" in (c.get("class") or "").lower() for c in clients):
                subprocess.run(["qutebrowser", ":config-source"], check=True, timeout=5)
        except (ValueError, OSError, subprocess.SubprocessError) as error:
            warn(f"qutebrowser refresh: {error}")


def ensure_fallback():
    if not PALETTE.exists():
        try:
            apply_palette(preset_palette("default"))
        except Exception as e:
            warn(f"could not apply fallback: {e}")


# ---------- commands ----------

def cmd_wallpaper(a):
    p = Path(a.path).expanduser()
    p = (p if p.is_absolute() else Path.cwd() / p).resolve()
    if not p.is_file():
        die(f"not a file: {p}")
    if p.suffix.lower() not in IMG_EXT:
        die(f"unsupported image type: {p.suffix}")
    if not os.access(p, os.R_OK):
        die(f"not readable: {p}")
    with lock():
        st = load_state()
        if not st.get("colorgen", True):
            st["wallpaper"] = str(p)          # remember it for when it's turned back on
            save_state(st)
            print("theme: color generation is off; wallpaper recorded only")
            return
        pinned = False
        try:
            pdata = load_toml(preset_path(st["preset"])) if st.get("mode") == "preset" else {}
            pinned = bool(pdata.get("override", False))
            if pinned:
                pal = merged(pdata.get("colors", {}))
                print(f"theme: preset '{st['preset']}' is pinned; keeping it")
            else:
                pal = from_wallpaper(p)
                st["mode"] = "wallpaper"
            apply_palette(pal)
            if pinned:
                sync_appearance(st, pal, pdata.get("appearance"))
        except Exception as e:
            ensure_fallback()
            die(f"theme unchanged: {e}")
        st["wallpaper"] = str(p)
        save_state(st)
        reload_gtk(st.get("mode_appearance", "dark") == "dark")   # after all GTK sync
    print("theme: applied from", "preset" if pinned else "wallpaper")


def cmd_preset(a):
    with lock():
        try:
            data = load_toml(preset_path(a.name))
            pal = merged(data.get("colors", {}))
            apply_palette(pal)
        except Exception as e:
            ensure_fallback()
            die(f"theme unchanged: {e}")
        st = load_state()
        st.update(mode="preset", preset="default" if a.name == "43pr-default" else a.name)
        mode = sync_appearance(st, pal, data.get("appearance"))   # light/dark GTK follows the preset
        save_state(st)
        reload_gtk(mode == "dark")                                # after all GTK sync
    print(f"theme: preset '{a.name}' applied")

def cmd_palette(a):
    """Apply a saved palette json (profiles saved with color generation on)."""
    p = Path(a.path).expanduser()
    if not p.is_file():
        die(f"not a file: {p}")
    with lock():
        try:
            pal = merged(json.loads(p.read_text()))
            apply_palette(pal)
        except Exception as e:
            ensure_fallback()
            die(f"theme unchanged: {e}")
        st = load_state()
        st["mode"] = "wallpaper"
        st["colorgen"] = True
        if a.wallpaper:
            st["wallpaper"] = str(Path(a.wallpaper).expanduser())
        mode = sync_appearance(st, pal)     # light/dark follows the palette
        save_state(st)
        reload_gtk(mode == "dark")
    print("theme: palette applied from", p)

def cmd_auto(a):
    """Back to wallpaper-driven mode, re-generating from the last wallpaper."""
    st = load_state()
    wp = st.get("wallpaper")
    if not wp or not Path(wp).is_file():
        try:
            wp = (CACHE / "last-wallpaper").read_text().strip()
        except OSError:
            wp = ""
    if not wp or not Path(wp).is_file():
        die("no readable wallpaper recorded yet; pick one first")
    a.path = wp
    st["mode"] = "wallpaper"
    save_state(st)
    cmd_wallpaper(a)


def cmd_apply(a):
    """Re-render templates from the current palette (or default on first run)."""
    with lock():
        try:
            pal = json.loads(PALETTE.read_text()) if PALETTE.exists() else preset_palette("default")
            apply_palette(merged(pal))
            mode = "dark" if desktop_style_palette({}) else load_state().get("mode_appearance", "dark")
            set_gtk_color_scheme(mode)   # first run / install
            reload_gtk(mode == "dark")   # after all GTK sync
        except Exception as e:
            die(f"apply failed: {e}")
    print("theme: re-rendered")


def queue_vivaldi_radius():
    script = Path(__file__).resolve().with_name("vivaldi-radius.py")
    subprocess.run(["systemd-run", "--user", "--quiet", "--collect",
                    "--unit=genesis-vivaldi-radius", sys.executable, str(script)],
                   stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)


def cmd_app_radius(a):
    """Update application frames using the current palette and window radius."""
    queue_vivaldi_radius()
    subprocess.run([sys.executable, str(CFG / "waybar/configure.py"), "window-style"], check=False)
    with lock():
        palette = CACHE / "effective-palette.json"
        if not palette.is_file():
            return
        colors = json.loads(palette.read_text())
        colors.update(application_surfaces(colors))
        apps = runpy.run_path(str(Path(__file__).resolve().with_name("app_themes.py")))
        source = ROOT / "templates" / "vivaldi.css"
        browser = render(source.read_text(), colors, "vivaldi")
        browser += apps["vivaldi_chrome"](CFG, colors["qs_accent"], colors["qs_accent2"])
        atomic_write(CACHE / "vivaldi-live.css", browser)
        apps["apply_app_themes"](CFG, colors, atomic_write, warn, False, include_editor=False)


def scheduled_mode():
    hour = datetime.now().hour
    return "light" if 7 <= hour < 19 else "dark"


def cmd_mode(a):
    if a.value not in ("dark", "light", "auto"):
        die("mode must be 'dark', 'light' or 'auto'")
    st = load_state()
    schedule = a.value == "auto"
    value = scheduled_mode() if schedule else a.value
    if getattr(a, "scheduled", False):
        if not st.get("automatic_mode") or st.get("mode_appearance") == value:
            return
        schedule = True
    st["automatic_mode"] = schedule
    st["mode_appearance"] = value
    save_state(st)
    set_gtk_color_scheme(value)             # sync GTK/libadwaita/portal color-scheme
    wp = st.get("wallpaper")
    if st.get("mode") == "wallpaper" and wp:
        cmd_wallpaper(argparse.Namespace(path=wp))   # reloads GTK itself
    else:
        with lock():
            reload_gtk(value == "dark")
        print(f"theme: mode set to {value} (no wallpaper active; will apply on next 'wallpaper' or 'auto')")


def cmd_preference(a):
    choices = {
        "wallpaper_scheme": {"auto", "scheme-content", "scheme-tonal-spot", "scheme-vibrant", "scheme-monochrome"},
        "pure_black": {"on", "off"},
        "standard_terminal_colors": {"on", "off"},
        "sync_app_scheme": {"on", "off"},
    }
    if a.value not in choices[a.key]:
        die(f"invalid value for {a.key}: {a.value}")
    with lock():
        st = load_state()
        if a.key == "wallpaper_scheme":
            st[a.key] = None if a.value == "auto" else a.value
        else:
            st[a.key] = a.value == "on"
        save_state(st)

    if a.key == "wallpaper_scheme" and st.get("mode") == "wallpaper" and st.get("wallpaper"):
        cmd_auto(a)
    else:
        cmd_apply(a)


def cmd_reset_appearance_preferences(a):
    with lock():
        st = load_state()
        for key in ("wallpaper_scheme", "pure_black", "standard_terminal_colors",
                    "sync_app_scheme", "automatic_mode"):
            st.pop(key, None)
        save_state(st)
    if st.get("mode") == "wallpaper" and st.get("wallpaper"):
        cmd_auto(a)
    else:
        cmd_apply(a)


def cmd_colorgen(a):
    """Enable/disable wallpaper-driven color generation."""
    if a.value not in ("on", "off"):
        die("colorgen must be 'on' or 'off'")
    with lock():
        st = load_state()
        st["colorgen"] = (a.value == "on")
        save_state(st)
    if a.value == "on" and load_state().get("wallpaper"):
        cmd_auto(a)    # regenerate from the last wallpaper right away
    else:
        print(f"theme: color generation {a.value}")


def cmd_list(a):
    st = load_state()
    for p in sorted(THEMES.glob("*.toml")):
        d = load_toml(p)
        mark = "*" if st.get("mode") == "preset" and st.get("preset") == p.stem else " "
        pin = " [pinned]" if d.get("override") else ""
        print(f"{mark} {p.stem:<16}{pin} {d.get('description', '')}")


def cmd_new(a):
    if not NAME.match(a.name):
        die(f"invalid preset name: {a.name!r}")
    dst = THEMES / f"{a.name}.toml"
    if dst.exists():
        die(f"already exists: {dst}")
    if a.source == "current":
        if not PALETTE.exists():
            die("no current palette yet")
        colors = json.loads(PALETTE.read_text())
    else:
        colors = preset_palette(a.source)
    lines = [f'name = "{a.name}"', f'description = "copied from {a.source}"',
             "override = false", "", "[colors]"]
    lines += [f'{k} = "{v}"' for k, v in colors.items()]
    atomic_write(dst, "\n".join(lines) + "\n")
    print(f"theme: created {dst}")


def cmd_status(a):
    print("state:  ", json.dumps(load_state()))
    print("palette:", PALETTE, "(exists)" if PALETTE.exists() else "(missing)")
    print("matugen:", shutil.which("matugen") or "NOT INSTALLED")


def cmd_toggle(a):
    st = load_state()
    current = st.get("mode_appearance", "dark")
    cmd_mode(argparse.Namespace(value="light" if current == "dark" else "dark"))


def main():
    ap = argparse.ArgumentParser(prog="theme.py")
    sp = ap.add_subparsers(dest="cmd", required=True)
    s = sp.add_parser("wallpaper"); s.add_argument("path"); s.set_defaults(f=cmd_wallpaper)
    s = sp.add_parser("preset"); s.add_argument("name"); s.set_defaults(f=cmd_preset)
    s = sp.add_parser("default"); s.set_defaults(f=cmd_preset, name="default")
    s = sp.add_parser("auto"); s.set_defaults(f=cmd_auto)
    s = sp.add_parser("apply"); s.set_defaults(f=cmd_apply)
    s = sp.add_parser("app-radius"); s.set_defaults(f=cmd_app_radius)
    s = sp.add_parser("mode"); s.add_argument("value"); s.set_defaults(f=cmd_mode)
    s = sp.add_parser("update-auto-mode"); s.set_defaults(f=cmd_mode, value="auto", scheduled=True)
    sp.add_parser("reset-appearance-preferences").set_defaults(f=cmd_reset_appearance_preferences)
    s = sp.add_parser("preference")
    s.add_argument("key", choices=("wallpaper_scheme", "pure_black", "standard_terminal_colors", "sync_app_scheme"))
    s.add_argument("value")
    s.set_defaults(f=cmd_preference)
    s = sp.add_parser("colorgen"); s.add_argument("value"); s.set_defaults(f=cmd_colorgen)
    s = sp.add_parser("list"); s.set_defaults(f=cmd_list)
    s = sp.add_parser("new"); s.add_argument("name")
    s.add_argument("source", nargs="?", default="default"); s.set_defaults(f=cmd_new)
    s = sp.add_parser("status"); s.set_defaults(f=cmd_status)
    s = sp.add_parser("toggle"); s.set_defaults(f=cmd_toggle)
    s = sp.add_parser("palette"); s.add_argument("path"); s.add_argument("--wallpaper"); s.set_defaults(f=cmd_palette)
    a = ap.parse_args()
    a.f(a)


if __name__ == "__main__":
    main()
