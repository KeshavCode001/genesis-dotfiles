#!/usr/bin/env python3
"""Generate the Waybar config from the graphical editor's settings."""
import ctypes
import fcntl
import hashlib
import json
import math
import os
import re
import runpy
import signal
import sys
import subprocess
import tempfile
from pathlib import Path

CONFIG_HOME = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
STATE = CONFIG_HOME / "quickshell" / "state" / "waybar.json"
SOURCE = Path(__file__).resolve().parent
RUNTIME = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "43pr" / "waybar"
DEFAULTS = json.loads((SOURCE / "layout.json").read_text())
MODULES = json.loads((SOURCE / "modules.json").read_text())
SECTIONS = ("left", "center", "right")
THEME_ROOT = CONFIG_HOME / "43pr"


def palette_css():
    theme = runpy.run_path(str(THEME_ROOT / "bin" / "theme.py"))
    template = THEME_ROOT / "templates" / "waybar-colors.css"
    active = theme["PALETTE"]
    if active.is_file():
        colors = theme["merged"](json.loads(active.read_text()))
    else:
        colors = theme["preset_palette"]("default")
    return theme["render"](template.read_text(), colors, "waybar")


def write(path, content):
    path.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=path.parent, mode="w", delete=False) as output:
        output.write(content)
    os.replace(output.name, path)


def normalize(settings):
    result = DEFAULTS | {key: settings[key] for key in DEFAULTS if key in settings}
    if result["position"] not in ("top", "bottom"):
        result["position"] = DEFAULTS["position"]
    if result["style"] not in ("floating", "strip", "rounded", "islands"):
        result["style"] = DEFAULTS["style"]
    for key, low, high in (("scale", 0.8, 2), ("margin", 0, 24),
                           ("spacing", 0, 20), ("visualizerBars", 4, 64),
                           ("visualizerGap", 0, 10), ("visualizerFps", 15, 60), ("opacity", 10, 100), ("fontSize", 8, 22),
                           ("fontWeight", 100, 900), ("radius", 0, 36), ("tint", 0, 50), ("popupRadius", -1, 36),
                           ("barHeight", 24, 80), ("groupPadding", 0, 30), ("panelBorder", 0, 6),
                           ("stripWidth", 40, 100), ("roundedWidth", 40, 100),
                           ("stripInward", 0, 36), ("roundedInward", 0, 36),
                           ("stripOutward", 0, 36), ("roundedOutward", 0, 36),
                           ("islandRail", 0, 16), ("islandCurve", 0, 36), ("islandDepth", 0, 36),
                           ("islandEnd", 0, 36), ("islandOuter", 0, 36),
                           ("edgeOpenDelay", 0, 1000), ("edgeCloseDelay", 100, 1600),
                           ("edgeTriggerSize", 2, 12), ("edgeAnimation", 0, 500),
                           ("edgePanelWidth", 320, 560), ("edgePanelHeight", 370, 850),
                           ("edgeScale", 100, 150), ("edgeRadius", 0, 36),
                           ("popupAnimation", 0, 500), ("popupTravel", 0, 120)):
        value = result[key]
        result[key] = max(low, min(high, value)) if type(value) in (int, float) else DEFAULTS[key]
    for key in ("reserveSpace", "clock24", "blur", "leftHover", "edgeBlur",
                "showLeft", "showCenter", "showRight"):
        if not isinstance(result[key], bool):
            result[key] = DEFAULTS[key]
    if result["popupBlur"] not in ("system", "on", "off"):
        result["popupBlur"] = "system"
    if result["popupPlacement"] not in ("bar", "center", "bottom"):
        result["popupPlacement"] = "bar"
    used = set()
    for section in SECTIONS:
        modules = result[section]
        result[section] = []
        if not isinstance(modules, list):
            modules = DEFAULTS[section]
        for name in modules:
            if isinstance(name, str) and name in MODULES and name not in used and name != "pulseaudio#microphone":
                result[section].append(name)
                used.add(name)
    return result


def current_variant():
    try:
        hub = json.loads((STATE.parent / "hub.json").read_text())
        presets = json.loads((STATE.parent.parent / "theme-types.json").read_text())
        choice = hub.get("themeType")
        variant = presets.get(choice) if choice != "minimal" else None
        overrides = hub.get("themeOverrides", {}).get(choice, {})
        opacity = overrides.get("opacity", (variant or {}).get("opacity"))
        opacity = max(.2, min(1, opacity)) if type(opacity) in (int, float) else None
        if variant:
            for key, low, high in (("stroke", 0, 8),
                                   ("shadow", 0, 14)):
                value = overrides.get(key)
                if type(value) in (int, float):
                    variant[key] = max(low, min(high, value))
        if choice == "terminal" and variant:
            variant["radius"] = 0
            variant["animations"] = overrides.get("animations") is True
            controls = overrides.get("terminalMotion", {})
            variant["terminalMotion"] = controls if isinstance(controls, dict) else {}
        return choice, variant, opacity
    except (OSError, ValueError):
        return None, None, None


def sync_window_opacity(opacity):
    path = RUNTIME / "window-opacity"
    value = f"{opacity if opacity is not None else 1:.4f}"
    if path.is_file() and path.read_text().strip() == value:
        return
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        statement = f"hl.config({{ decoration = {{ active_opacity = {value}, inactive_opacity = {value} }} }})"
        reply = subprocess.check_output(["hyprctl", "eval", statement], text=True).strip()
        if reply != "ok":
            raise RuntimeError(f"Hyprland rejected window opacity: {reply}")
    write(path, value + "\n")


def motion_rules(options, profile):
    def number(key, fallback, low, high):
        value = options.get(key)
        return max(low, min(high, value)) if type(value) in (int, float) else fallback

    def choice(key, fallback, values):
        value = options.get(key)
        return value if value in values else fallback

    curve = {"terminal": "terminalSnap", "minimal": "genesisMinimal", "sekai": "genesisSekai"}[profile]
    x1, y1, x2, y2 = (
        number(key, default, 0, high) for key, default, high in
        (("x1", .22, 1), ("y1", .52, 1.6), ("x2", .32, 1), ("y2", 1, 1.6))
    )
    rules = [f'hl.curve("{curve}", {{ type = "bezier", points = {{ {{{x1}, {y1}}}, {{{x2}, {y2}}} }} }})']
    settled = curve
    if y1 > 1 or y2 > 1:
        settled = curve + "Settle"
        rules.append(f'hl.curve("{settled}", {{ type = "bezier", '
                     f'points = {{ {{{x1}, {min(1, y1)}}}, {{{x2}, {min(1, y2)}}} }} }})')
    workspace_leaves = ("workspaces", "specialWorkspace")
    window_leaves = ("windowsIn", "windowsOut")
    bounce_leaves = (*window_leaves, "windowsMove", "layersIn", "layersOut", *workspace_leaves)
    default_strength = number("bounceStrength", 100, 0, 100)

    size = round(number("size", 70, 0, 100))
    bounce_size = round(number("bounceSize", 60, 0, 85))

    def bezier_peak(second_y):
        # With the first y point at .58 and the second above 1, the
        # derivative has exactly one zero inside the curve.
        first_y = .58
        quadratic = 1 + 3 * (first_y - second_y)
        linear = 2 * (second_y - 2 * first_y)
        t = 2 * first_y / (math.sqrt(linear**2 - 4 * quadratic * first_y) - linear)
        return 3 * (1 - t)**2 * t * first_y + 3 * (1 - t) * t**2 * second_y + t**3

    def bounce_easing(leaf, style):
        strength = number(leaf + "BounceStrength", default_strength, 0, 100) / 100
        if strength == 0:
            return settled
        excess = .015
        popin = leaf in window_leaves and style.startswith("popin")
        if leaf in window_leaves:
            excess = .022
        if popin:
            # Convert a fraction of the full window size into animation progress.
            initial_size = bounce_size / 100
            size_delta = .05 if leaf == "windowsIn" else min(.035, initial_size * .25)
            excess = size_delta / (1 - initial_size)
            if excess == 0:
                return settled
        target = 1 + excess * strength
        low, high = 1.0, 6.0
        for _ in range(20):
            mid = (low + high) / 2
            if bezier_peak(mid) < target:
                low = mid
            else:
                high = mid
        a, b, c, d = .24, .58, .48, (low + high) / 2
        # Closing Pop-in shrinks immediately so the expanding tiles have room.
        if leaf.endswith("Out") and not popin:
            a, b, c, d = 1 - c, 1 - d, 1 - a, 1 - b
        name = curve + leaf[0].upper() + leaf[1:] + "Bounce"
        rules.append(f'hl.curve("{name}", {{ type = "bezier", '
                     f'points = {{ {{{a:.4f}, {b:.4f}}}, {{{c:.4f}, {d:.4f}}} }} }})')
        return name

    slides = ("slide", "slide top", "slide bottom", "slide left", "slide right")
    window_styles = (*slides, "popin", "gnomed")
    layer_styles = (*slides, "popin", "fade")
    workspace_styles = ("slide", "slidefade", "slidevert", "slidefadevert", "fade")
    specs = (
        ("windowsIn", 1.8, "slide bottom", window_styles),
        ("windowsOut", 1.4, "slide bottom", window_styles),
        ("windowsMove", 1.8, "", ()),
        ("workspaces", 1.8, "slidefade", workspace_styles),
        ("specialWorkspace", 1.8, "slidefade", workspace_styles),
        ("layersIn", 1.8, "fade", layer_styles),
        ("layersOut", 1.4, "fade", layer_styles),
        ("fadeIn", number("windowsInSpeed", 1.8, .5, 10), "", ()),
        ("fadeOut", number("windowsOutSpeed", 1.4, .5, 10), "", ()),
        ("fadeSwitch", 1.8, "", ()),
        ("fadePopups", 1.8, "", ()),
        ("border", 1.8, "", ()),
    )
    def window_bounces(leaf):
        return (options.get(leaf + "Easing") == "bounce"
                and options.get(leaf + "Enabled") is not False
                and options.get(leaf + "Style") != "gnomed")

    opening_bounces = window_bounces("windowsIn")
    closing_bounces = window_bounces("windowsOut")
    closing_popin = closing_bounces and options.get("windowsOutStyle") == "popin"
    if profile in ("minimal", "sekai"):
        # Avoid accumulating translucent window samples over the blurred backdrop.
        rules.append('hl.config({ decoration = { motion_blur = { enabled = false } } })')
    reflow_curve = curve + "Reflow"
    dismiss_curve = curve + "Dismiss"
    if opening_bounces or closing_bounces:
        rules.append(f'hl.curve("{reflow_curve}", {{ type = "bezier", points = {{ {{0.39, 0.575}}, {{0.565, 1}} }} }})')
    if closing_bounces:
        dismiss_points = "{0.23, 0.40}, {0.49, 1}" if closing_popin else "{0.58, 0}, {0.86, 0.45}"
        rules.append(f'hl.curve("{dismiss_curve}", {{ type = "bezier", points = {{ {dismiss_points} }} }})')
    required_leaves = set(window_leaves) | {"windowsMove", "workspaces"}
    if profile == "terminal" or opening_bounces:
        required_leaves.add("fadeIn")
    if profile == "terminal" or closing_bounces:
        required_leaves.add("fadeOut")
    for leaf, speed, default_style, styles in specs:
        # Keep existing inheritance until a newly exposed animation is customized.
        if leaf not in required_leaves and not any(
            key.startswith(leaf) for key in options if isinstance(key, str)
        ) and not (leaf == "specialWorkspace" and "distance" in options):
            continue
        speed = number(leaf + "Speed", speed, .5, 10)
        enabled = "false" if options.get(leaf + "Enabled") is False else "true"
        style = choice(leaf + "Style", default_style, styles) if styles else ""
        effect = options.get(leaf + "Easing")
        if style == "popin" and leaf.startswith("windows"):
            style += f" {bounce_size if effect == 'bounce' else size}%"
        if leaf in workspace_leaves and style != "fade" and (profile == "terminal" or "distance" in options):
            default_distance = 100 if style in ("slide", "slidevert") else 15
            distance = round(number("distance", default_distance, 0, 100))
            style += f" {distance}%"
        style_param = f', style = "{style}"' if style else ""
        easing = settled if leaf != "layersIn" else curve
        if profile != "terminal" and effect in (None, "theme") and (leaf.startswith("fade") or leaf == "border"):
            easing = "default"
        bounce = leaf in bounce_leaves and style not in ("fade", "gnomed") and effect == "bounce"
        if bounce:
            easing = bounce_easing(leaf, style)
        if leaf == "windowsMove" and (opening_bounces or closing_bounces):
            easing = reflow_curve
            if opening_bounces:
                speed = min(speed, number("windowsInSpeed", 1.8, .5, 10) * .6)
        elif leaf == "fadeIn" and opening_bounces:
            enabled = "false"
        elif leaf == "fadeOut" and closing_bounces and enabled == "true":
            easing = dismiss_curve
            speed = number("windowsOutSpeed", 1.4, .5, 10)
            if closing_popin:
                speed *= .72
        rules.append(f'hl.animation({{ leaf = "{leaf}", enabled = {enabled}, speed = {speed}, '
                     f'bezier = "{easing}"{style_param} }})')
    # Layer translation and opacity are separate leaves in Hyprland.
    for leaf, fallback in (("layersIn", 1.8), ("layersOut", 1.4)):
        if leaf + "Speed" in options or leaf + "Enabled" in options:
            speed = number(leaf + "Speed", fallback, .5, 10)
            enabled = "false" if options.get(leaf + "Enabled") is False else "true"
            fade_leaf = "fade" + leaf[0].upper() + leaf[1:]
            rules.append(f'hl.animation({{ leaf = "{fade_leaf}", enabled = {enabled}, '
                         f'speed = {speed}, bezier = "{settled}" }})')
    return "\n".join(rules) + "\n"


def sync_window_style(variant, opacity, choice):
    compositor = 'hl.config({ decoration = { rounding = 8 } })\n'
    if variant:
        stroke = round(variant["stroke"])
        offset = round(variant.get("shadow", 5)) if stroke and choice == "sekai" else 0
        compositor = (
            f'hl.config({{ general = {{ border_size = {stroke} }}, '
            f'decoration = {{ rounding = {round(variant["radius"])}, '
            f'border_part_of_window = {"false" if choice == "sekai" else "true"}, '
            f'shadow = {{ enabled = {"true" if offset else "false"}, '
            f'offset = {{ {offset}, {offset} }}, range = 1, sharp = true }} }} }})\n'
        )
    if choice == "sekai" and (RUNTIME / "colors.css").exists():
        # Restore Accent 2 immediately on reload, before Quickshell's timer fires.
        secondary = re.search(r"@define-color bar_secondary #([0-9a-fA-F]{6});",
                              (RUNTIME / "colors.css").read_text())
        if secondary:
            inactive = f'"rgba({secondary[1]}ff)"'
            compositor += (f'hl.config({{ general = {{ col = {{ inactive_border = {inactive} }} }}, '
                           f'decoration = {{ shadow = {{ color_inactive = {inactive} }} }} }})\n')
    sync_window_opacity(opacity)
    if choice == "terminal":
        animation = "true" if (variant or {}).get("animations") else "false"
        controls = (variant or {}).get("terminalMotion", {})
        blur = "true" if animation == "true" and controls.get("blur") is not False else "false"
        samples = controls.get("samples", 32)
        samples = max(1, min(64, samples)) if type(samples) is int else 32
        compositor += (
            f'hl.config({{ animations = {{ enabled = {animation} }}, decoration = {{ '
            f'blur = {{ enabled = false }}, motion_blur = {{ enabled = {blur}, samples = {samples} }} }} }})\n'
            'hl.layer_rule({ name = "genesis-terminal-no-blur", match = { namespace = ".*" }, '
            'blur = false, blur_popups = false })\n'
        )
        if animation == "true":
            compositor += motion_rules(controls, choice)
    if choice in ("minimal", "sekai"):
        shell = STATE.parent.parent
        presets = json.loads((shell / "motion-presets.json").read_text())
        hub = json.loads((STATE.parent / "hub.json").read_text())
        overrides = hub.get("themeOverrides", {}).get(choice, {})
        controls = overrides.get("motion", {})
        compositor += motion_rules(presets[choice] | (controls if isinstance(controls, dict) else {}), choice)
        policy = overrides.get("motionPolicy")
        if policy in ("on", "off"):
            enabled = "true" if policy == "on" else "false"
            compositor += f'hl.config({{ animations = {{ enabled = {enabled} }} }})\n'
    path = RUNTIME / "theme-type.lua"
    if path.exists() and path.read_text() == compositor:
        return
    write(path, compositor)
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "reload", "config-only"], check=True, stdout=subprocess.DEVNULL)


def panel_opacity(profile, window_opacity):
    return window_opacity if profile == "terminal" and window_opacity is not None else 0.35


def sync_upstream(settings):
    def update(path, values):
        current = json.loads(path.read_text()) if path.is_file() else {}
        for key, value in values.items():
            current[key] = current.get(key, {}) | value if isinstance(value, dict) else value
        content = json.dumps(current, indent=2) + "\n"
        if not path.exists() or path.read_text() != content:
            write(path, content)

    base = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "genesis-upstream"
    if not base.is_dir():
        return
    choice, variant, window_opacity = current_variant()
    opacity = panel_opacity(choice, window_opacity)
    update(CONFIG_HOME / "asura/config.json", {
        "generalOpacity": opacity,
        "generalRadius": system_radius(variant),
        "autoUpdate": False, "appThemingEnabled": False, "colorsAutoGenerate": False, "alertsPopups": False,
    })
    update(CONFIG_HOME / "serpantinum/settings.json", {
        "general": {"quickactions": settings["leftHover"], "uiScale": settings["edgeScale"] / 100},
        "dock": {"enabled": False},
        "theme": {"fontFamily": (variant or {}).get("fontFamily", "Roboto Serif"),
                  "genesisFontWeight": (variant or {}).get("fontWeight", 700), "elementOpacity": round(opacity * 100), "borderRadius": system_radius(variant),
                  "genesisEdgeRadius": 0 if choice == "terminal" else settings["edgeRadius"],
                  "genesisTerminal": choice == "terminal",
                  "blurBackground": choice != "terminal" and settings["edgeBlur"], "genesisTint": bar_tint(settings),
                  "genesisSekai": variant if choice == "sekai" else None},
    })


def system_radius(variant):
    return round(variant["radius"]) if variant else 8


def bar_tint(settings):
    value = settings["tint"]
    return value / 100


def bar_colors(settings):
    palette = dict(re.findall(r"@define-color (\w+) (#[0-9a-fA-F]{6});",
                              (RUNTIME / "colors.css").read_text()))
    primary = palette["bar_accent"]
    surface = palette["bar_surface"]
    tint = bar_tint(settings)
    fill = "#" + "".join(
        f"{round(int(surface[i:i+2], 16) * (1 - tint) + int(primary[i:i+2], 16) * tint):02x}"
        for i in (1, 3, 5)
    )
    return primary, palette["bar_secondary"], fill


def sync_rofi(settings, choice, variant):
    path = CONFIG_HOME / "rofi" / "theme-type.rasi"
    if not path.parent.is_dir():
        return
    accent, secondary, fill = bar_colors(settings)
    alpha = round(settings["opacity"] * 255 / 100)
    radius = system_radius(variant)
    appearance = ""
    if choice == "sekai":
        secondary = accent
    if variant:
        stroke = round(variant["stroke"])
        shadow = round(variant.get("shadow", 5))
        appearance = f"""
* {{ genesis-frame: "{stroke}:{shadow}:{accent[1:]}:{secondary[1:]}"; genesis-seam: {stroke + (min(2, shadow) if settings["position"] == "top" else 0) if stroke and settings["style"] == "strip" else 0}; }}
window {{ border: {stroke}px solid; border-color: @border-color; }}
inputbar, element, button {{ border-radius: {radius}px; }}
"""
        if choice == "sekai" and shadow:
            appearance += f"""
window {{ border: 0px {shadow}px {shadow}px 0px solid; border-color: @border-color; }}
mainbox {{ border: {stroke}px solid; border-color: @border-color; }}
"""
    appearance += f"""
* {{
    font: "{(variant or {}).get('fontFamily', 'Roboto Serif')}{' Bold' if (variant or {}).get('fontWeight', 700) == 700 else ''} 11";
    genesis-system-radius: {radius}px;
    popup-top-radius: 0px 0px {radius}px {radius}px;
    popup-bottom-radius: {radius}px {radius}px 0px 0px;
}}
window {{ border-radius: {radius}px; background-color: {fill}{alpha:02x}; }}
inputbar, element, button, textbox, error-message {{ border-radius: {radius}px; }}
"""
    if not path.is_file() or path.read_text() != appearance:
        write(path, appearance)


def strip_frame(settings, height, stroke, shadow):
    scale = settings["scale"]
    inward = min(height // 2, round(settings["stripInward"] * scale))
    outward = min(height // 2, round(settings["stripOutward"] * scale))
    if not (inward or outward or stroke):
        return ""

    thick = stroke + shadow if stroke else 0
    end = inward + outward + thick + 1
    width = 2 * end + 1
    position = settings["position"]
    bottom = position == "bottom"
    vertical = position in ("left", "right")
    primary, _, fill = bar_colors(settings)
    panel_paint = f'fill="{fill}" fill-opacity="{settings["opacity"] / 100:.2f}"'

    def path(x, y, w, h):
        shoulder = min(inward, h // 2)
        radius = min(outward, h // 2)
        right, lower = x + w, y + h
        return (f"M {x} {y} H {right} Q {right - shoulder} {y} {right - shoulder} {y + shoulder} "
                f"V {lower - radius} Q {right - shoulder} {lower} {right - shoulder - radius} {lower} "
                f"H {x + shoulder + radius} Q {x + shoulder} {lower} {x + shoulder} {lower - radius} "
                f"V {y + shoulder} Q {x + shoulder} {y} {x} {y} Z")

    transform = f' transform="translate(0 {height}) scale(1 -1)"' if bottom else ""
    if stroke:
        top, lower = (thick, stroke) if bottom else (stroke, thick)
        # Punch out the interior so the accent layers do not affect panel opacity.
        interior = path(stroke, top, width - stroke - thick, height - top - lower)
        outer = path(0, 0, width, height)
        shapes = (f'<path fill="{primary}" fill-rule="evenodd" d="{outer} {interior}"/>'
                  f'<path {panel_paint} d="{interior}"/>')
    else:
        shapes = f'<path {panel_paint} d="{path(0, 0, width, height)}"/>'
    if vertical:
        for name, offset in (("top", 0), ("bottom", width - end)):
            rotation = (f"matrix(0 1 1 0 0 {-offset})" if position == "left"
                        else f"matrix(0 1 -1 0 {height} {-offset})")
            write(RUNTIME / f"strip-{name}.svg",
                  f'<svg xmlns="http://www.w3.org/2000/svg" width="{height}" height="{end}" '
                  f'viewBox="0 0 {height} {end}"><g transform="{rotation}">{shapes}</g></svg>\n')
        direction = "right" if position == "left" else "left"
        center = "linear-gradient(@bar_panel, @bar_panel)"
        if stroke:
            center = (f"linear-gradient(to {direction}, @bar_accent {stroke}px, "
                      f"@bar_panel {stroke}px, @bar_panel calc(100% - {thick}px), "
                      f"@bar_accent calc(100% - {thick}px))")
        return f"""
window#waybar {{
    background-color: transparent;
    border: none;
    border-radius: 0;
    background-image: url("strip-top.svg"), url("strip-bottom.svg"), {center};
    background-position: center top, center bottom, center;
    background-size: 100% {end}px, 100% {end}px, 100% calc(100% - {2 * end}px);
    background-repeat: no-repeat;
}}
.modules-left {{ margin-top: {end}px; }}
.modules-right {{ margin-bottom: {end}px; }}
"""
    for side, start in (("left", 0), ("right", width - end)):
        write(RUNTIME / f"strip-{side}.svg",
              f'<svg xmlns="http://www.w3.org/2000/svg" width="{end}" height="{height}" '
              f'viewBox="{start} 0 {end} {height}"><g{transform}>{shapes}</g></svg>\n')

    center = "linear-gradient(@bar_panel, @bar_panel)"
    if stroke:
        center = (f"linear-gradient(to bottom, @bar_accent {stroke}px, "
                  f"@bar_panel {stroke}px, @bar_panel calc(100% - {thick}px), "
                  f"@bar_accent calc(100% - {thick}px))")
    css = f"""
window#waybar {{
    background-color: transparent;
    border: none;
    border-radius: 0;
    background-image:
        url("strip-left.svg"), url("strip-right.svg"),
        {center};
    background-position: left top, right top, center;
    background-size: {end}px 100%, {end}px 100%, calc(100% - {2 * end}px) 100%;
    background-repeat: no-repeat;
    padding: 0 {end}px;
}}
"""
    if stroke:
        launcher_settings = CONFIG_HOME / "rofi/settings.json"
        try:
            launcher_width = max(420, min(1600, int(json.loads(launcher_settings.read_text()).get("width", 1000))))
        except (OSError, ValueError, TypeError):
            launcher_width = 1000

        # Keep the shaped end caps and cover only the edge between the popup shoulders.
        edge = "top" if bottom else "bottom"
        opposite = "bottom" if bottom else "top"
        edge_color = "@bar_accent"
        edge_size = stroke if bottom else thick
        opposite_color = "@bar_accent"
        opposite_size = thick if bottom else stroke
        for popup, width in (("overview", 1392), ("launcher", launcher_width)):
            half = width / 2
            css += f"""
window#waybar.genesis-popup-{popup} {{
    background-image: url("strip-left.svg"), url("strip-right.svg"),
        linear-gradient(to right,
            {edge_color} calc(50% - {half:g}px),
            transparent calc(50% - {half:g}px),
            transparent calc(50% + {half:g}px),
            {edge_color} calc(50% + {half:g}px)),
        linear-gradient({opposite_color}, {opposite_color}),
        linear-gradient(@bar_panel, @bar_panel);
    background-position: left top, right top, center {edge}, center {opposite}, center;
    background-size: {end}px 100%, {end}px 100%,
        calc(100% - {2 * end}px) {edge_size}px,
        calc(100% - {2 * end}px) {opposite_size}px,
        calc(100% - {2 * end}px) 100%;
}}
"""
    return css


def build(settings):
    choice, variant, opacity = current_variant()
    if choice == "terminal":
        settings = settings | {
            "panelBorder": 0, "radius": 0, "tint": 0,
            "roundedInward": 0, "roundedOutward": 0,
        }
    settings = settings | {"opacity": round(panel_opacity(choice, opacity) * 100)}
    visualizer = (SOURCE / "visualizer.conf").read_text()
    for option, key in (("bars", "visualizerBars"), ("framerate", "visualizerFps")):
        visualizer = re.sub(rf"^{option}\s*=.*$", f"{option} = {round(settings[key])}",
                            visualizer, flags=re.MULTILINE)
    write(RUNTIME / "visualizer.conf", visualizer)
    write(RUNTIME / "visualizer-ui.ini",
          f"[Visualizer]\nbars={round(settings['visualizerBars'])}\n"
          f"gap={round(settings['visualizerGap'])}\nposition={settings['position']}\n")
    scale = settings["scale"]
    style = settings["style"]
    bar_opacity = settings["opacity"] / 100
    margin = settings["margin"]
    edge = 0 if style in ("strip", "islands") else max(4, margin) if style == "rounded" else margin
    side = 0 if style in ("strip", "islands") else edge + 4
    font_px = round(settings["fontSize"] * scale)
    font = (variant or {}).get("fontFamily", "Roboto Serif")
    font_weight = max((variant or {}).get("fontWeight", 700), round(settings["fontWeight"] / 100) * 100)
    inset = max(2, round(3 * scale))
    height = max(round(settings["barHeight"] * scale), round(1.5 * font_px) + 2 * inset + 4)
    position = settings["position"]
    vertical = position in ("left", "right")
    options = {
        "layer": "top",
        "position": settings["position"],
        "width" if vertical else "height": height,
        # QuickShell holds the work area while Waybar rebuilds its layer.
        "exclusive": False,
        "fixed-center": True,
        "reload_style_on_change": True,
    }
    ends = ("top", "bottom") if vertical else ("left", "right")
    for direction in ("top", "bottom", "left", "right"):
        options[f"margin-{direction}"] = side if direction in ends else edge if direction == position else 0
    config = MODULES | options
    width_percent = settings.get(f"{style}Width", 100)
    if width_percent < 100 and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        try:
            monitors = json.loads(subprocess.check_output(["hyprctl", "-j", "monitors"], timeout=2))
            monitor = next((display for display in monitors if display["focused"]), monitors[0])
            pixels = monitor["height" if vertical != bool(monitor["transform"] % 2) else "width"]
            inset_width = max(side, round(pixels / monitor["scale"] * (100 - width_percent) / 200))
            config.update({f"margin-{end}": inset_width for end in ends})
        except (OSError, ValueError, KeyError, IndexError, subprocess.SubprocessError):
            pass
    config["tray"] = MODULES["tray"] | {"icon-size": round(16 * scale)}
    config["clock"] = MODULES["clock"] | {"format": "{:%H:%M}" if settings["clock24"] else "{:%I:%M %p}"}
    if vertical:
        config["clock"].update(format="{:%H\n%M}" if settings["clock24"] else "{:%I\n%M\n%p}",
                               tooltip=True, **{"tooltip-format": "{:%A, %d %B · %H:%M}"})
        config["battery"] = MODULES["battery"] | {"format": "{capacity}%", "format-charging": "{capacity}%",
                                                 "tooltip-format": "Battery: {capacity}%"}
        config["pulseaudio"] = MODULES["pulseaudio"] | {"format": "󰕾", "tooltip-format": "Volume: {volume}%"}
        config["mpris"] = MODULES["mpris"] | {"format": "󰎆", "format-paused": "󰏤", "tooltip-format": "{artist} · {title}"}
    if settings["workspaceLabels"] == "kanji":
        config["hyprland/workspaces"] = MODULES["hyprland/workspaces"] | {
            "format-icons": dict(zip(map(str, range(1, 11)), "一二三四五六七八九十")),
        }
    if choice == "terminal":
        config["custom/launcher"] = MODULES["custom/launcher"] | {"format": "󰣇"}
        if settings["workspaceLabels"] != "kanji":
            config["hyprland/workspaces"] = MODULES["hyprland/workspaces"] | {"format": "{id}"}
        config["cpu"] = MODULES["cpu"] | {"format": "CPU {usage}"}
        config["memory"] = MODULES["memory"] | {"format": "RAM {percentage}"}
    visible_sections = {section for section in SECTIONS if settings[section] and (
        style not in ("islands", "floating") or settings[f"show{section.title()}"]
    )}
    for section in SECTIONS:
        modules = settings[section]
        if vertical:
            modules = ["pulseaudio" if module == "group/audio" else module for module in modules]
        group = f"group/section-pill#{section}"
        config[f"modules-{section}"] = [group] if section in visible_sections else []
        config[group] = {"orientation": "inherit", "modules": modules}
    group_padding = round(settings["groupPadding"] * scale)
    group_padding_css = f"{min(group_padding, 12)}px 0" if vertical else f"{inset}px {group_padding}px"
    metrics = f"""
@define-color bar_panel alpha(mix(@bar_surface, @bar_accent, {settings["tint"] / 100:.2f}), {bar_opacity:.2f});
* {{ font-family: "{font}", "Iosevka Nerd Font Propo", "Noto Sans CJK SC", sans-serif; font-size: {font_px}px; font-weight: {font_weight}; {"letter-spacing: -0.55px;" if font == "Roboto Serif" else ""} }}
#section-pill {{
    padding: {group_padding_css};
    border-radius: {round(settings["radius"] * scale)}px;
    border-width: {round(settings["panelBorder"])}px;
}}
#section-pill > * + * {{ margin-{"top" if vertical else "left"}: {round(settings["spacing"] * scale)}px; }}
#section-pill.empty {{ padding: 0; border-width: 0; }}
#clock, #battery, #custom-power, #custom-notifications, #pulseaudio, #tray,
#custom-settings, #custom-launcher, #custom-wallpaper, #backlight, #cpu, #memory, #network, #bluetooth, #mpris {{
    padding: {"2px 5px" if vertical else f"0 {round(7 * scale)}px"};
}}
#custom-star-sidebar {{
    padding: {"2px 0" if vertical else f"0 {group_padding}px"};
    font-size: {round(font_px * 1.45)}px;
    color: @bar_accent;
    text-shadow: 0 0 5px alpha(@bar_accent, 0.55);
}}
#workspaces button {{ padding: {"3px 0" if vertical else f"0 {round(8 * scale)}px"}; }}
"""
    if choice == "terminal":
        metrics += f"""
window#waybar #section-pill {{
    min-height: {height}px;
    padding: 0 {group_padding}px;
}}
"""
    if vertical:
        metrics += f"""
#section-pill label, #workspaces button {{
    min-width: {max(1, height - 2 * round(settings["panelBorder"]) - 12)}px;
}}
"""
    shared = RUNTIME / "colors.css"
    if not shared.exists() or "@define-color bar_surface " not in shared.read_text():
        write(shared, palette_css())
    # Keep the same footprint for strip, rounded and floating themes.
    reserve = height + max(4, margin) if settings["reserveSpace"] else 0
    # Non-exclusive layers start inside the work area. Offset back to the screen edge.
    config[f"margin-{position}"] -= reserve
    zone = RUNTIME / "reservation.json"
    geometry = json.dumps({"edge": position, "size": reserve})
    if not zone.exists() or zone.read_text() != geometry:
        write(zone, geometry)
    config_path = RUNTIME / "config.json"
    previous_position = json.loads(config_path.read_text()).get("position") if config_path.exists() else None
    config_content = json.dumps(config, indent=2) + "\n"
    if not config_path.exists() or config_path.read_text() != config_content:
        write(config_path, config_content)
    if previous_position != config["position"] and os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "reload", "config-only"], check=True, stdout=subprocess.DEVNULL)
    write(RUNTIME / "metrics.css", metrics)
    css = (SOURCE / "style.css").read_text()
    if style == "islands" and vertical:
        radius = min(height // 2, round(settings["islandEnd"] * scale))
        corners = f"0 {radius}px {radius}px 0" if position == "left" else f"{radius}px 0 0 {radius}px"
        rail = round(settings["islandRail"] * scale)
        shoulder = round(settings["islandCurve"] * scale)
        depth = min(height, round(settings["islandDepth"] * scale))
        _, _, fill = bar_colors(settings)
        if shoulder and depth:
            for end in ("top", "bottom"):
                transform = ("translate(100 0) scale(-1 1) " if position == "right" else "")
                if end == "bottom":
                    transform += "translate(0 100) scale(1 -1)"
                curve = round(100 * depth / max(1, height))
                write(RUNTIME / f"island-side-{end}.svg",
                      '<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" '
                      'viewBox="0 0 100 100" preserveAspectRatio="none">'
                      f'<path transform="{transform}" fill="{fill}" fill-opacity="{bar_opacity:.2f}" '
                      f'd="M 0 0 Q 0 {curve} 100 100 H 0 Z"/></svg>\n')
        css += f"""
@define-color island_surface alpha({fill}, {bar_opacity:.2f});
window#waybar {{ border-{position}: {rail}px solid @island_surface; }}
#section-pill {{ background-color: @island_surface; border: none; border-radius: {corners}; }}
"""
        for section in visible_sections:
            if not shoulder or not depth:
                break
            ends = {"left": ("bottom",), "center": ("top", "bottom"), "right": ("top",)}[section]
            top_radius = 0 if "top" in ends else radius
            bottom_radius = 0 if "bottom" in ends else radius
            seam_corners = (f"0 {top_radius}px {bottom_radius}px 0" if position == "left"
                            else f"{top_radius}px 0 0 {bottom_radius}px")
            gradients = ", ".join(f'url("island-side-{end}.svg")' for end in ends)
            positions = ", ".join(f"{position} {end}" for end in ends)
            sizes = ", ".join(f"100% {shoulder}px" for _ in ends)
            padding = " ".join(f"{shoulder if end in ends else 0}px 0" for end in ("top", "bottom"))
            css += f"""
.modules-{section} #section-pill {{ border-radius: {seam_corners}; }}
.modules-{section} {{
    padding: {padding};
    background-image: {gradients};
    background-position: {positions};
    background-size: {sizes};
    background-repeat: no-repeat;
}}
"""
    elif style == "islands":
        edge_side = settings["position"]
        inner_side = "bottom" if edge_side == "top" else "top"
        corner = variant["radius"] if choice == "sekai" and variant else round(settings["islandEnd"] * scale)
        outer = round(settings["islandOuter"] * scale)
        rail = round(settings["islandRail"] * scale)
        shoulder = round(settings["islandCurve"] * scale)
        # End the shoulder on the straight side of the pill. Below that point
        # the rounded end recedes, leaving a slit between the two backgrounds.
        pill_height = max(1, height - rail)
        corner = min(corner, pill_height // 2)
        outer = min(outer, pill_height // 2)
        shoulder_depth = min(round(settings["islandDepth"] * scale), pill_height - corner)
        has_curve = shoulder > 0 and shoulder_depth > 0
        shoulder = max(1, shoulder)
        shoulder_depth = max(1, shoulder_depth)
        corners = f"0 0 {corner}px {corner}px" if edge_side == "top" else f"{corner}px {corner}px 0 0"
        css += f"""
@define-color island_surface @bar_panel;
window#waybar {{
    border-{edge_side}: {rail}px solid @island_surface;
}}
#section-pill {{
    background-color: @island_surface;
    background-clip: padding-box;
    border: none;
    border-radius: {corners};
    padding: {max(1, inset - 1)}px {round(settings["groupPadding"] * scale)}px;
}}
/* Paint concave shoulders outside the three rectangular content groups. */
.modules-left {{
    padding-right: {shoulder}px;
    background-image: radial-gradient(ellipse {shoulder}px {shoulder_depth}px at right {inner_side}, transparent 96%, @island_surface 100%);
    background-position: right {edge_side};
}}
.modules-center {{
    padding: 0 {shoulder}px;
    background-image: radial-gradient(ellipse {shoulder}px {shoulder_depth}px at left {inner_side}, transparent 96%, @island_surface 100%),
                      radial-gradient(ellipse {shoulder}px {shoulder_depth}px at right {inner_side}, transparent 96%, @island_surface 100%);
    background-position: left {edge_side}, right {edge_side};
}}
.modules-right {{
    padding-left: {shoulder}px;
    background-image: radial-gradient(ellipse {shoulder}px {shoulder_depth}px at left {inner_side}, transparent 96%, @island_surface 100%);
    background-position: left {edge_side};
}}
.modules-left, .modules-center, .modules-right {{
    background-repeat: no-repeat;
    background-size: {shoulder}px {shoulder_depth}px;
}}
.modules-left #section-pill {{
    border-radius: {f"{outer}px 0 {corner}px {outer}px" if edge_side == "top" else f"{outer}px {corner}px 0 {outer}px"};
}}
.modules-right #section-pill {{
    border-radius: {f"0 {outer}px {outer}px {corner}px" if edge_side == "top" else f"{corner}px {outer}px {outer}px 0"};
}}
#section-pill.empty {{ background: transparent; padding: 0; }}
"""
        for section in SECTIONS:
            if not has_curve or section not in visible_sections:
                css += f".modules-{section} {{ background-image: none; padding: 0; }}\n"
    elif style != "floating":
        radius = round(settings["radius"] * scale) if style == "rounded" else 0
        if width_percent < 100 or style == "strip":
            radius = round(settings[f"{style}Outward"] * scale)
        css += f"""
window#waybar {{
    background-color: @bar_panel;
    border-radius: {radius}px;
}}
#section-pill, #section-pill.empty {{
    background-color: transparent;
    border-color: transparent;
}}
"""
        inward = round(settings["roundedInward"] * scale) if style == "rounded" and width_percent < 100 else 0
        if vertical:
            radius = min(radius, height // 2)
            inner = "right" if position == "left" else "left"
            corners = f"{radius}px"
            inward = min(inward, height // 2)
            css += f"window#waybar {{ border-radius: {corners}; }}\n"
            if inward:
                css += f"""
window#waybar {{
    background-color: transparent;
    background-image:
        radial-gradient(circle at {inner} top, transparent {inward}px, @bar_panel {inward + 1}px),
        radial-gradient(circle at {inner} bottom, transparent {inward}px, @bar_panel {inward + 1}px),
        linear-gradient(@bar_panel, @bar_panel);
    background-position: center top, center bottom, center;
    background-repeat: no-repeat;
    background-size: 100% {inward}px, 100% {inward}px, 100% calc(100% - {2 * inward}px + 2px);
    padding: {inward}px 0;
}}
"""
        elif inward:
            edge_side = settings["position"]
            inner_side = "bottom" if edge_side == "top" else "top"
            corners = f"0 0 {radius}px {radius}px" if edge_side == "top" else f"{radius}px {radius}px 0 0"
            css += f"""
window#waybar {{
    border-radius: {corners};
    background-color: transparent;
    background-image:
        radial-gradient(circle at left {inner_side}, transparent {inward}px, @bar_panel {inward + 1}px),
        radial-gradient(circle at right {inner_side}, transparent {inward}px, @bar_panel {inward + 1}px),
        linear-gradient(@bar_panel, @bar_panel);
    background-position: left center, right center, center;
    background-repeat: no-repeat;
    background-size: {inward}px 100%, {inward}px 100%, calc(100% - {2 * inward}px) 100%;
    padding: 0 {inward}px;
}}
"""
    shadow = min(2, round((variant or {}).get("shadow", 5)))
    if choice == "sekai" and variant and style == "floating":
        stroke = round(variant["stroke"])
        css += f"#section-pill:not(.empty) {{ border: {stroke}px solid @bar_accent; }}\n"
        if style != "islands":
            css += f"#section-pill {{ border-radius: {variant['radius']}px; }}\n"
        css += """
#section-pill {
    background-color: @bar_panel;
    border-style: solid;
    border-color: @bar_accent;
    box-shadow: none;
}
#section-pill.empty { background: transparent; border: none; box-shadow: none; }
#section-pill button, #section-pill button:hover, #section-pill button.active,
#clock, #custom-power, #custom-settings, #custom-star-sidebar, #custom-notifications {
    border-radius: 0;
}
"""
        thick = stroke + shadow if stroke else 0
        css += f"#section-pill:not(.empty) {{ border-width: {stroke}px {thick}px {thick}px {stroke}px; }}\n"
    elif choice == "sekai" and variant:
        stroke = round(variant["stroke"])
        thick = stroke + shadow if stroke else 0
        css += f"""
window#waybar {{
    border: solid @bar_accent;
    border-width: {stroke}px {thick}px {thick}px {stroke}px;
}}
#section-pill, #section-pill button {{ border-color: transparent; box-shadow: none; }}
"""
    if choice == "terminal" and style == "floating":
        css += f"\n@define-color terminal_panel alpha(#0b0b0b, {bar_opacity:.2f});\n"
        css += (SOURCE / "terminal.css").read_text()
    if style == "strip":
        stroke = round(variant["stroke"]) if variant else 0
        css += strip_frame(settings, height, stroke, shadow)
    sync_window_style(variant, opacity, choice)
    sync_rofi(settings, choice, variant)
    sync_popup_surface(settings)
    write(RUNTIME / "style.css", css)


def sync_popup_surface(settings):
    popup_surface = json.dumps({"fill": bar_colors(settings)[2], "opacity": settings["opacity"] / 100}) + "\n"
    surface_path = RUNTIME / "popup-surface.json"
    if not surface_path.exists() or surface_path.read_text() != popup_surface:
        write(surface_path, popup_surface)


def sync_blur(enabled, popup_blur, edge_blur):
    path = RUNTIME / "blur.lua"
    value = "true" if enabled else "false"
    rule = (
        'hl.layer_rule({ name = "43pr-waybar-blur", match = { namespace = "^waybar$" }, '
        f'blur = {value}, blur_popups = true, ignore_alpha = 0.05 }})\n'
    )
    rule += (
        'hl.layer_rule({ name = "43pr-bar-matched-blur", match = { namespace = "^43pr-asura-(launcher|minimal-overview)$" }, '
        f'blur = {value}, ignore_alpha = 0.05, no_anim = true }})\n'
    )
    if popup_blur != "system":
        value = "true" if popup_blur == "on" else "false"
        rule += (
            'hl.layer_rule({ name = "43pr-popup-blur-override", match = { namespace = "^43pr-bar-popups$" }, '
            f'blur = {value}, ignore_alpha = 0.01 }})\n'
        )
    popup = enabled if popup_blur == "system" else popup_blur == "on"
    rule += (
        'hl.layer_rule({ match = { namespace = "^43pr-asura-popups(-attached)?$" }, '
        f'blur = {str(popup).lower()}, ignore_alpha = 0.05, no_anim = true }})\n'
        'hl.layer_rule({ match = { namespace = "^qs-floating-(overlay|edge)$" }, '
        f'blur = {str(edge_blur).lower()}, ignore_alpha = 0.01 }})\n'
    )
    if path.exists() and path.read_text() == rule:
        return
    write(path, rule)
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "reload", "config-only"], check=True, stdout=subprocess.DEVNULL)


def enable_click_filter():
    source = SOURCE / "ignore-secondary-click.c"
    library = RUNTIME / "ignore-secondary-click.so"
    if not library.exists() or library.stat().st_mtime_ns < source.stat().st_mtime_ns:
        flags = subprocess.check_output(["pkg-config", "--cflags", "--libs", "gtk+-3.0"], text=True).split()
        with tempfile.TemporaryDirectory(dir=RUNTIME) as build_dir:
            output = Path(build_dir) / library.name
            subprocess.run(["cc", "-shared", "-fPIC", "-o", str(output), str(source), *flags], check=True)
            os.replace(output, library)

    modules = os.environ.get("GTK_MODULES")
    os.environ["GTK_MODULES"] = f"{modules}:{library}" if modules else str(library)


def claim_bar_session():
    """Keep one managed Waybar per display and stop it with its shell."""
    parent = os.getppid()
    libc = ctypes.CDLL(None, use_errno=True)
    pr_set_pdeathsig = 1
    if libc.prctl(pr_set_pdeathsig, signal.SIGTERM, 0, 0, 0) != 0:
        raise OSError(ctypes.get_errno(), "Could not tie Waybar to Quickshell")
    if os.getppid() != parent:
        raise SystemExit(0)

    session_dir = Path(os.environ.get("XDG_RUNTIME_DIR") or RUNTIME)
    session_dir.mkdir(parents=True, exist_ok=True)
    display = Path(os.environ.get("WAYLAND_DISPLAY", "wayland-0")).name
    fd = os.open(session_dir / f"genesis-waybar-{display}.lock", os.O_CREAT | os.O_RDWR, 0o600)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        raise SystemExit(0)
    os.set_inheritable(fd, True)


def main():
    mode = sys.argv[1]
    if mode == "run":
        claim_bar_session()
    if mode == "refresh-palette":
        settings = normalize(json.loads(STATE.read_text()) if STATE.exists() else DEFAULTS)
        choice, variant, opacity = current_variant()
        if settings["style"] == "strip" or (
            settings["style"] == "islands" and settings["position"] in ("left", "right")
        ):
            # These layouts bake palette colors into their SVG edges.
            build(settings)
        else:
            settings = settings | {"opacity": round(panel_opacity(choice, opacity) * 100)}
            if choice == "terminal":
                settings = settings | {"tint": 0}
            sync_rofi(settings, choice, variant)
            sync_popup_surface(settings)
        stylesheet = RUNTIME / "style.css"
        if stylesheet.is_file():
            palette = (RUNTIME / "colors.css").read_bytes()
            digest = hashlib.sha256(palette).hexdigest()
            previous = stylesheet.read_text()
            css = re.sub(r"(?m)^/\* Matugen palette: [a-f0-9]+ \*/\n", "", previous)
            updated = css + f"/* Matugen palette: {digest} */\n"
            # A write to the watched entry point also refreshes palette-dependent SVGs.
            if previous != updated:
                stylesheet.write_text(updated)
        return
    if mode == "pick-opacity":
        path = STATE.parent / "hub.json"
        hub = json.loads(path.read_text()) if path.exists() else {}
        opacity = max(.2, min(1, float(sys.argv[2])))
        choice = hub.get("themeType", "minimal")
        overrides = hub.setdefault("themeOverrides", {})
        overrides.setdefault(choice, {})["opacity"] = opacity
        if sys.argv[3] == "1":
            hub["bgAlpha"] = opacity
        write(path, json.dumps(hub, indent=2) + "\n")
    if mode in ("window-style", "pick-opacity"):
        choice, variant, opacity = current_variant()
        settings = normalize(json.loads(STATE.read_text()) if STATE.exists() else DEFAULTS)
        surface_path = RUNTIME / "popup-surface.json"
        try:
            previous_opacity = json.loads(surface_path.read_text()).get("opacity")
        except (OSError, ValueError):
            previous_opacity = None
        if choice == "terminal" and previous_opacity != panel_opacity(choice, opacity):
            build(settings)
        else:
            sync_window_style(variant, opacity, choice)
        sync_upstream(settings)
        return
    try:
        settings = json.loads(sys.argv[2]) if mode == "apply" else json.loads(STATE.read_text())
    except (OSError, json.JSONDecodeError):
        if mode == "apply":
            raise
        settings = DEFAULTS
    settings = normalize(settings)
    theme_layouts = {"enter-minimal": "strip", "enter-sekai": "floating", "enter-terminal": "rounded"}
    if mode in theme_layouts:
        settings["style"] = theme_layouts[mode]
    build(settings)
    sync_upstream(settings)
    sync_blur(settings["blur"], settings["popupBlur"], settings["edgeBlur"])
    wallpaper = CONFIG_HOME / "hypr/scripts/terminal-wallpaper.sh"
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE") and wallpaper.is_file() and mode != "run":
        subprocess.run(["bash", str(wallpaper), "sync"], check=False)
    if mode != "refresh":
        write(STATE, json.dumps(settings, indent=2) + "\n")
    if mode in theme_layouts:
        subprocess.run(["qs", "ipc", "call", "bar", "reload"], check=False)
    if mode == "run":
        try:
            enable_click_filter()
        except (OSError, subprocess.SubprocessError) as error:
            print(f"Waybar tray right-click filter unavailable: {error}", file=sys.stderr)
        os.execvp("waybar", ["waybar", "-c", str(RUNTIME / "config.json"), "-s", str(RUNTIME / "style.css")])


if __name__ == "__main__":
    main()
