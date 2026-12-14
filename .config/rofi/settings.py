"""Apply the settings hub's Rofi appearance options."""
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from urllib.parse import urlencode

root = Path.home() / ".config" / "rofi"
state = root / "settings.json"
defaults = dict(position="center", radius=0, width=1000, height=8, inset=14,
                blur=True, wallpaper=True, border=2, barSlide=True,
                icons=False, iconSize=20, font="Monocraft", fontSize=11, prompt="Search applications…",
                match="normal", searchSort=True, caseSensitive=False, cycle=True, clickToExit=True,
                rowPadding=4, spacing=0, scrollbar=True, followTheme=True, opacity=80, appPreview=False)


def write(path, content):
    with tempfile.NamedTemporaryFile(mode="w", dir=root, delete=False) as output:
        output.write(content)
    os.replace(output.name, path)


def hyprland(query):
    try:
        return json.loads(subprocess.check_output(["hyprctl", "-j", query], timeout=1))
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def select_row(prompt, rows):
    if not rows:
        subprocess.run(["notify-send", prompt, "No results found"], check=False)
        return None
    labels = (" ".join(label.split()) for label, _ in rows)
    result = subprocess.run(
        ["rofi", "-dmenu", "-p", prompt, "-no-custom", "-no-show-icons",
         "-format", "i", "-theme", str(root / "terminal.rasi"),
         "-theme-str", "element { children: [element-text]; } listview { lines: 12; }"],
        input="\n".join(labels), text=True, stdout=subprocess.PIPE,
    )
    if result.returncode == 0 and (index := result.stdout.strip()).isdigit() and int(index) < len(rows):
        return rows[int(index)][1]
    return None


def focus_window(address):
    if re.fullmatch(r"0x[0-9a-fA-F]+", address):
        subprocess.run(["hyprctl", "dispatch", f'hl.dsp.focus({{ window = "address:{address}" }})'], check=True)


def pick_window(browsers=False):
    rows = []
    for client in hyprland("clients") or []:
        if not client.get("mapped") or client.get("hidden"):
            continue
        app = client.get("class", "")
        if browsers and not (app.startswith("vivaldi-") or "qutebrowser" in app):
            continue
        if browsers and app.startswith("vivaldi-") and app != "vivaldi-stable":
            continue
        address = client.get("address", "")
        if not re.fullmatch(r"0x[0-9a-fA-F]+", address):
            continue
        workspace = client.get("workspace", {}).get("name", "?")
        title = client.get("title") or app
        rows.append((f"[{workspace}]  {app}  ·  {title}", (address, app)))
    selected = select_row("Browser tabs" if browsers else "Switch window", rows)
    if selected:
        focus_window(selected[0])
    return selected


def open_browser_tabs():
    if not (selected := pick_window(browsers=True)):
        return
    address, app = selected
    if "qutebrowser" in app:
        executable = Path.home() / ".local/bin/qutebrowser"
        subprocess.run([str(executable) if executable.is_file() else "qutebrowser",
                        ":cmd-set-text -s :buffer"], check=True)
    else:
        subprocess.run(["hyprctl", "dispatch",
                        f'hl.dsp.send_shortcut({{ mods = "", key = "F2", window = "address:{address}" }})'],
                       check=True)


def open_note():
    registry = root.parent / "obsidian/obsidian.json"
    try:
        vaults = json.loads(registry.read_text()).get("vaults", {}).values()
    except (OSError, ValueError):
        vaults = []
    rows = []
    for vault in vaults:
        directory = Path(vault["path"])
        for folder, subdirs, files in os.walk(directory):
            subdirs[:] = sorted(x for x in subdirs if not x.startswith("."))
            for name in sorted(files):
                if name.endswith(".md") and not name.startswith("."):
                    path = Path(folder) / name
                    rows.append((f"{path.stem}  ·  {directory.name}/{path.parent.relative_to(directory)}", path))
    if note := select_row("Obsidian notes", rows):
        subprocess.run(["xdg-open", "obsidian://open?" + urlencode({"path": str(note)})], check=True)


def queue_song():
    result = subprocess.run(["mpc", "--format", "%file%", "listall"], capture_output=True, text=True)
    if result.returncode:
        subprocess.run(["notify-send", "RMPC queue", "Could not reach MPD"], check=False)
        return
    songs = [(f"{Path(path).stem}  ·  {Path(path).parent}", path)
             for path in result.stdout.splitlines() if path]
    if song := select_row("Queue in RMPC", songs):
        subprocess.run(["mpc", "--", "add", song], stdout=subprocess.DEVNULL, check=True)
        subprocess.run(["notify-send", "Queued in RMPC", Path(song).stem], check=False)


def actions():
    entries = {
        "Applications": [sys.executable, __file__, "--launch"],
        "Switch window": pick_window,
        "Open Obsidian note": open_note,
        "Queue a song in RMPC": queue_song,
        "Find a browser tab": open_browser_tabs,
        "Desktop settings": ["qs", "ipc", "call", "settings", "show"],
        "Edit launcher": ["qs", "ipc", "call", "settings", "rofi"],
        "Edit bar": ["qs", "ipc", "call", "settings", "bar"],
        "Notifications and quick settings": ["qs", "ipc", "call", "sidepanel", "keyboard"],
        "Wallpapers": ["bash", str(root.parent / "hypr/scripts/wallpaper-picker.sh")],
        "Window opacity": ["bash", str(root.parent / "hypr/scripts/opacity.sh")],
        "Keyboard shortcuts": ["qs", "ipc", "call", "cheatsheet", "toggle"],
    }
    result = subprocess.run(["rofi", "-dmenu", "-p", "Desktop actions", "-no-custom",
                             "-no-show-icons", "-theme", str(root / "terminal.rasi")],
                            input="\n".join(entries), text=True, stdout=subprocess.PIPE)
    if result.returncode == 0 and (command := entries.get(result.stdout.rstrip("\n"))):
        if callable(command):
            command()
        else:
            os.execvp(command[0], command)


def desktop_profile():
    try:
        choice = json.loads((root.parent / "quickshell/state/hub.json").read_text()).get("themeType")
    except (OSError, ValueError, AttributeError):
        choice = None
    return choice if choice in ("terminal", "sekai") else "minimal"


def saved_settings():
    try:
        data = json.loads(state.read_text())
        return data if isinstance(data, dict) else {}
    except (OSError, ValueError):
        return {}


def load_settings(profile=None):
    profile = profile or desktop_profile()
    saved = saved_settings()
    profiles = saved.get("profiles", {})
    shared = {key: saved[key] for key in defaults if key in saved}
    appearance = {
        "minimal": dict(position="bar", width=1000, height=8, fontSize=11, spacing=5,
                        rowPadding=7, scrollbar=False, barSlide=True),
        "sekai": dict(position="center"),
        "terminal": dict(position="center", width=580, height=7, fontSize=12,
                         rowPadding=7, spacing=2, scrollbar=False),
    }
    settings = defaults | shared | appearance[profile] | profiles.get(profile, {})
    if settings["followTheme"]:
        themes = json.loads((root.parent / "quickshell/theme-types.json").read_text())
        preset = themes[profile]
        settings["font"] = preset["fontFamily"] + (" Bold" if preset["fontWeight"] == 700 else "")
    return settings


def application_background(settings):
    if not settings["followTheme"]:
        return f"080808{round(255 * settings['opacity'] / 100):02x}"
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "43pr"
    try:
        palette = json.loads((cache / "effective-palette.json").read_text())
        fill = palette.get("app_bg", palette.get("qs_bg", "#000000"))
    except (OSError, ValueError):
        fill = "#000000"
    try:
        opacity = float(json.loads((cache / "waybar/popup-surface.json").read_text())["opacity"])
    except (OSError, ValueError, KeyError):
        opacity = .35
    return f"{fill.lstrip('#')}{round(255 * max(.2, min(1, opacity))):02x}"


def attached_background(settings, profile, position):
    if profile == "minimal" and position == "bar" and settings["followTheme"]:
        try:
            generated = (root / "theme-type.rasi").read_text()
            match = re.search(r"window \{ border-radius: \d+px; background-color: #([0-9a-f]{8});",
                              generated, re.IGNORECASE)
            if match:
                return match[1]
        except OSError:
            pass
    return application_background(settings)


def apply_application_list(command, settings, profile=None, shaped=False, background=None, prompt=None):
    css = (root / "applications.rasi").read_text()
    font = json.dumps(f"{settings['font']} {settings['fontSize']}", ensure_ascii=False)
    prompt = json.dumps(prompt or settings["prompt"], ensure_ascii=False)
    children = "[element-icon, element-text]" if settings["icons"] else "[element-text]"
    css += f"""
* {{ font: {font}; }}
entry {{ placeholder: {prompt}; text-color: @fg; placeholder-color: @fg-muted; }}
listview {{ lines: {settings['height']}; fixed-height: true; spacing: {settings['spacing']}px; scrollbar: {str(settings['scrollbar']).lower()}; }}
element {{ children: {children}; padding: {settings['rowPadding']}px 6px; spacing: 8px; }}
element-icon {{ size: {settings['iconSize']}px; }}
"""
    if profile == "minimal":
        css += """
inputbar { children: [textbox-search-icon, entry]; spacing: 10px; padding: 10px 14px;
           background-color: @bg-hover; border: 1px solid; border-color: @accent-soft; border-radius: 24px; }
textbox-search-icon { str: "⌕"; expand: false; text-color: @accent-soft; vertical-align: 0.5; }
element { border-radius: 24px; }
element normal.normal, element alternate.normal { background-color: transparent; }
element selected.normal, element selected.active, element selected.urgent {
    background-color: @accent-surface; text-color: @bg-solid;
}
"""
    elif profile == "sekai":
        css += """
mainbox { padding: 12px; spacing: 8px; border-color: @accent; }
inputbar { background-color: transparent; padding: 9px 12px; border: 2px solid; border-color: @accent; border-radius: 5px; }
listview { spacing: 3px; }
element { border: 1px solid; border-color: transparent; border-radius: 4px; }
element normal.normal, element alternate.normal { background-color: transparent; }
element selected.normal, element selected.active, element selected.urgent {
    background-color: @accent; border: 1px 3px 3px 1px; border-color: #10131c; text-color: @accent-ink;
}
"""
    elif profile == "terminal":
        css += """
inputbar { border: 1px solid; border-color: @accent; }
element selected.normal, element selected.active, element selected.urgent {
    background-color: @bg-hover; border: 0px 0px 0px 3px; border-color: @accent; text-color: @accent;
}
"""
    if not shaped:
        radius = "" if settings["followTheme"] else f"border-radius: {settings['radius']}px;"
        css += f"window {{ {radius} background-color: #{background or application_background(settings)}; }}\n"
    if settings["appPreview"]:
        css += """
mainbox { orientation: horizontal; children: [imagebox, results]; }
imagebox { enabled: true; expand: true; background-image: url("~/.cache/43pr/rofi-wallpaper", height); }
results { orientation: vertical; children: [inputbar, listview, message]; expand: true; spacing: 4px; }
"""
    command += [
        "-show-icons" if settings["icons"] else "-no-show-icons",
        "-matching", settings["match"],
        "-sort" if settings["searchSort"] else "-no-sort",
        "-case-sensitive" if settings["caseSensitive"] else "-no-case-sensitive",
        "-cycle" if settings["cycle"] else "-no-cycle",
        "-click-to-exit" if settings["clickToExit"] else "-no-click-to-exit",
        "-theme-str", css,
    ]


def apply_application_override(command):
    override = root / "custom.rasi"
    if override.is_file():
        command += ["-theme-str", override.read_text()]


def edit_advanced():
    override = root / "custom.rasi"
    if not override.exists():
        write(override, "/* Rofi application search overrides. Example: element { padding: 6px; } */\n")
    os.execvp("xdg-open", ["xdg-open", str(override)])



def launch(mode):
    opacity_picker = mode == "--opacity"
    clipboard = mode == "--clipboard"
    profile = desktop_profile()
    settings = load_settings(profile)
    position = settings["position"]
    command = ["rofi", "-dmenu", "-p", "", "-format", "f\ts"] if opacity_picker else ["rofi", "-show", "drun"]
    if clipboard:
        command = ["rofi", "-dmenu", "-p", ""]
    overview = root.parent / "quickshell/upstream/launch.sh"
    if profile == "minimal" and not clipboard and overview.is_file():
        focused = next((monitor for monitor in hyprland("monitors") or [] if monitor["focused"]), {})
        bar_file = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "43pr/waybar/config.json"
        try:
            bar_edge = json.loads(bar_file.read_text()).get("position", "top")
        except (OSError, ValueError):
            bar_edge = "top"
        edge_index = {"left": 0, "top": 1, "right": 2, "bottom": 3}.get(bar_edge, 1)
        depth = focused.get("reserved", [0, 0, 0, 0])[edge_index]
        if focused and position == "bar":
            levels = (hyprland("layers") or {}).get(focused["name"], {}).get("levels", {})
            bar_layer = next((layer for group in levels.values() for layer in group
                              if layer["namespace"] == "waybar"), None)
            if bar_layer:
                x, y = bar_layer["x"] - focused["x"], bar_layer["y"] - focused["y"]
                rotated = focused["transform"] % 2
                screen_width = focused["height" if rotated else "width"] / focused["scale"]
                screen_height = focused["width" if rotated else "height"] / focused["scale"]
                depth = {"left": x + bar_layer["w"], "top": y + bar_layer["h"],
                         "right": screen_width - x, "bottom": screen_height - y}[bar_edge]
        native_settings = settings | {"barDepth": depth}
        try:
            result = subprocess.run(
                ["bash", str(overview), "menu", "launcher", json.dumps(native_settings),
                 "opacity" if opacity_picker else "apps", os.environ.get("GENESIS_OPACITY_CURRENT", "")],
                timeout=1, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
            )
            if result.returncode == 0:
                return
        except (OSError, subprocess.TimeoutExpired):
            pass
    if overview.is_file():
        try:
            subprocess.run(["bash", str(overview), "menu", "close"], timeout=0.5,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        except (OSError, subprocess.TimeoutExpired):
            pass
    environment = os.environ.copy()
    for key in ("REVEAL", "ATTACHED", "SHAPE", "FRAME", "SEAM"):
        environment.pop("GENESIS_ROFI_" + key, None)
    try:
        hub = json.loads((root.parent / "quickshell/state/hub.json").read_text())
    except (OSError, ValueError):
        hub = {}
    opacity = hub.get("themeOverrides", {}).get("terminal", {}).get("opacity", 0.97)
    opacity = max(0.2, min(1, opacity)) if type(opacity) in (int, float) else 0.97
    terminal_background = f"#080808{round(opacity * 255):02x}"
    prompt = "Window opacity · Type 2–10" if opacity_picker else None
    if opacity_picker:
        command += ["-select", environment.get("GENESIS_OPACITY_CURRENT", "")]
    if profile == "terminal":
        if position == "bar":
            bar_path = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "43pr/waybar/config.json"
            bar = json.loads(bar_path.read_text()) if bar_path.exists() else {}
            position = "south" if bar.get("position") == "bottom" else "north"
        elif position == "slide-bottom":
            position = "south"
        if position not in ("center", "north", "south", "west", "east",
                             "northwest", "northeast", "southwest", "southeast"):
            position = "center"
        width = max(420, min(1600, int(settings["width"])))
        rows = max(3, min(16, int(settings["height"])))
        border = max(0, min(6, int(settings["border"])))
        inset = max(0, min(80, int(settings["inset"])))
        x = inset if "west" in position else -inset if "east" in position else 0
        y = inset if "north" in position else -inset if "south" in position else 0
        command += ["-theme", str(root / "terminal.rasi"), "-p",
                    "Clipboard" if clipboard else "Applications"]
        command += ["-no-show-icons", "-theme-str", """
inputbar { background-color: #101010; }
element { children: [element-text]; }
element selected.normal, element selected.active { background-color: #202020; }
"""]
        command += ["-theme-str", f"""
window {{ background-color: {terminal_background}; location: {position}; anchor: {position};
          width: {width}px; border: {border}px solid; x-offset: {x}px; y-offset: {y}px; }}
listview {{ lines: {rows}; }}
"""]
        if not clipboard:
            apply_application_list(command, settings, profile, background=terminal_background[1:], prompt=prompt)
            apply_application_override(command)
        os.execvpe(command[0], command, environment)
    if clipboard:
        os.execvpe(command[0], command, environment)
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    bar_path = cache / "43pr/waybar/config.json"
    bar = json.loads(bar_path.read_text()) if bar_path.exists() else {}
    background = attached_background(settings, profile, position)
    side = position == "bar" and bar.get("position") in ("left", "right")
    if position in ("bar", "slide-bottom"):
        edge = "bottom" if position == "slide-bottom" or bar.get("position") == "bottom" else "top"
        anchor = "south" if edge == "bottom" else "north"
        if side:
            anchor = "west" if bar["position"] == "left" else "east"
        animated = Path.home() / ".local/libexec/genesis/rofi"
        if profile == "minimal" and not side and settings["barSlide"] and animated.is_file():
            command[0] = str(animated)
            environment["GENESIS_ROFI_REVEAL"] = edge
            if position == "bar":
                environment["GENESIS_ROFI_ATTACHED"] = "1"

        monitors = hyprland("monitors") or []
        monitor = next((entry for entry in monitors if entry["focused"]), None)
        offset = 0
        width = max(420, int(settings["width"]))
        bar_layer = None
        if monitor:
            layers = (hyprland("layers") or {}).get(monitor["name"], {}).get("levels", {})
            bar_layer = next((layer for group in layers.values() for layer in group
                              if layer["namespace"] == "waybar"), None)
            axis = "width" if monitor["transform"] % 2 else "height"
            screen_bottom = monitor["y"] + monitor[axis] / monitor["scale"]
            reserved = monitor["reserved"][3 if edge == "bottom" else 1]
            depth = 0
            if position == "bar" and bar_layer and not side:
                depth = (screen_bottom - bar_layer["y"] if edge == "bottom"
                         else bar_layer["y"] + bar_layer["h"] - monitor["y"])
                width = min(width, bar_layer["w"])
            # Rofi's anchor is relative to the usable area, not the screen.
            offset = round((depth - reserved) * (-1 if edge == "bottom" else 1))
            command += ["-m", monitor["name"]]

        shape = ""
        theme = root / "theme-type.rasi"
        if position == "bar" and "GENESIS_ROFI_REVEAL" in environment and theme.is_file():
            generated_theme = theme.read_text()
            appearance = re.search(r"window \{ border-radius: (\d+)px; background-color: #([0-9a-f]{8});",
                                   generated_theme)
            if appearance:
                environment["GENESIS_ROFI_SHAPE"] = f"{appearance[1]}:{background}"
                frame = re.search(r"genesis-frame: \"([^\"]+)\";", generated_theme)
                if frame:
                    environment["GENESIS_ROFI_FRAME"] = frame[1]
                    seam = re.search(r"genesis-seam: (\d+);", generated_theme)
                    if bar_layer and seam:
                        environment["GENESIS_ROFI_SEAM"] = seam[1]
                        offset += int(seam[1]) * (1 if edge == "bottom" else -1)
                shape = "window { background-color: transparent; }"
        if side:
            width = min(width, 680)
        command += ["-wayland-layer", "top", "-no-click-to-exit", "-theme-str", f"""
window {{ location: {anchor}; anchor: {anchor}; width: {width}px;
         border: 0px; border-radius: @popup-{edge}-radius;
         x-offset: 0px; y-offset: {0 if side else offset}px; }}
{shape}
mainbox {{ border: 0px; orientation: vertical; padding: 16px {30 if shape else 16}px; spacing: 12px;
          children: [ "inputbar", "message", "listview" ]; }}
inputbar {{ expand: false; background-color: @bg-hover; text-color: @fg; border: 0px; border-radius: @genesis-system-radius; }}
element {{ border: 0px; border-radius: @genesis-system-radius; }}
listview {{ lines: {settings['height']}; fixed-height: true; }}
"""]
    else:
        inset = settings["inset"]
        x = inset if "west" in position else -inset if "east" in position else 0
        y = inset if "north" in position else -inset if "south" in position else 0
        command += ["-theme-str", f"""
window {{ location: {position}; anchor: {position}; width: {settings['width']}px;
          x-offset: {x}px; y-offset: {y}px; }}
listview {{ lines: {settings['height']}; }}
"""]
    shaped = "GENESIS_ROFI_SHAPE" in environment
    apply_application_list(command, settings, profile, shaped=shaped, background=background, prompt=prompt)
    if profile == "minimal" and position in ("bar", "slide-bottom"):
        command += ["-theme-str", f"mainbox {{ padding: 16px {30 if shaped else 16}px; spacing: 12px; }}"]
    apply_application_override(command)
    os.execvpe(command[0], command, environment)


if len(sys.argv) == 1:
    print(json.dumps(load_settings()))
elif sys.argv[1] == "--defaults":
    print(json.dumps(defaults))
elif sys.argv[1] == "--edit-advanced":
    edit_advanced()
elif sys.argv[1] == "--actions":
    actions()
elif sys.argv[1] in ("--launch", "--opacity", "--clipboard"):
    launch(sys.argv[1])
else:
    settings = defaults | json.loads(sys.argv[1])
    position = settings["position"]
    if position not in ("center", "north", "south", "west", "east",
                        "northwest", "northeast", "southwest", "southeast", "bar", "slide-bottom"):
        raise ValueError("Invalid Rofi position")
    if position in ("bar", "slide-bottom"):
        position = "center"
    for key, low, high in (("radius", 0, 40), ("width", 420, 1600),
                           ("height", 3, 16), ("inset", 0, 80), ("border", 0, 6),
                           ("fontSize", 8, 28), ("rowPadding", 0, 16), ("spacing", 0, 16),
                           ("iconSize", 12, 48), ("opacity", 20, 100)):
        settings[key] = max(low, min(high, int(settings[key])))
    if settings["match"] not in ("normal", "regex", "glob", "fuzzy", "prefix"):
        raise ValueError("Invalid Rofi search mode")
    for key in ("font", "prompt"):
        if not isinstance(settings[key], str) or len(settings[key]) > 120 or any(ord(c) < 32 for c in settings[key]):
            raise ValueError(f"Invalid Rofi {key}")
    inset = settings["inset"]
    x = inset if "west" in position else -inset if "east" in position else 0
    y = inset if "north" in position else -inset if "south" in position else 0
    radius = settings["radius"]
    theme = (
        f"window {{ location: {position}; anchor: {position}; width: {settings['width']}px;"
        f" x-offset: {x}px; y-offset: {y}px; border: {settings['border']}px solid; }}\n"
        f"listview {{ lines: {settings['height']}; }}\n"
        f"window, inputbar, element, button, textbox, error-message {{ border-radius: {radius}px; }}\n"
        f"imagebox {{ enabled: {'true' if settings['wallpaper'] else 'false'}; }}\n"
    )
    # Keep the controls visible when hiding the wallpaper pane by removing only its image.
    if not settings["wallpaper"]:
        theme = theme.replace("imagebox { enabled: false; }",
                              "imagebox { background-image: none; }")
    write(root / "appearance.rasi", theme)
    write(root / "blur.lua", "return " + ("true" if settings["blur"] else "false") + "\n")
    slide = settings["position"] if settings["barSlide"] and settings["position"] in ("bar", "slide-bottom") else ""
    write(root / "attached.lua", f"return {json.dumps(slide)}\n")
    saved = saved_settings()
    saved.setdefault("profiles", {})[desktop_profile()] = settings
    write(state, json.dumps(saved, indent=2) + "\n")
    subprocess.run([sys.executable, str(root.parent / "waybar/configure.py"), "refresh"], check=False)
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "reload", "config-only"], check=True, stdout=subprocess.DEVNULL)
