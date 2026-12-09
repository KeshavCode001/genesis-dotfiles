"""Apply the settings hub's Rofi appearance options."""
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

root = Path.home() / ".config" / "rofi"
state = root / "settings.json"
defaults = dict(position="center", radius=0, width=1000, height=8, inset=14,
                blur=True, wallpaper=True, border=2, barSlide=True)


def write(path, content):
    with tempfile.NamedTemporaryFile(mode="w", dir=root, delete=False) as output:
        output.write(content)
    os.replace(output.name, path)


def hyprland(query):
    try:
        return json.loads(subprocess.check_output(["hyprctl", "-j", query], timeout=1))
    except (OSError, ValueError, subprocess.SubprocessError):
        return None


def launch(opacity_picker=False):
    settings = defaults | (json.loads(state.read_text()) if state.exists() else {})
    position = "bar" if opacity_picker else settings["position"]
    command = ["rofi", "-dmenu", "-p", "", "-no-custom"] if opacity_picker else ["rofi", "-show", "drun"]
    overview = root.parent / "quickshell/upstream/launch.sh"
    if overview.is_file():
        try:
            subprocess.run(["bash", str(overview), "menu", "close"], timeout=0.5,
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
        except (OSError, subprocess.TimeoutExpired):
            pass
    environment = os.environ.copy()
    for key in ("REVEAL", "ATTACHED", "SHAPE", "FRAME", "SEAM"):
        environment.pop("GENESIS_ROFI_" + key, None)
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    bar_path = cache / "43pr/waybar/config.json"
    bar = json.loads(bar_path.read_text()) if bar_path.exists() else {}
    bar_state = root.parent / "quickshell/state/waybar.json"
    if (not opacity_picker and position != "slide-bottom" and bar_state.is_file()
            and json.loads(bar_state.read_text()).get("style") == "islands"):
        position = "bar"
    side = position == "bar" and bar.get("position") in ("left", "right")
    if position in ("bar", "slide-bottom"):
        edge = "bottom" if position == "slide-bottom" or bar.get("position") == "bottom" else "top"
        anchor = "south" if edge == "bottom" else "north"
        if side:
            anchor = "west" if bar["position"] == "left" else "east"
        animated = Path.home() / ".local/libexec/genesis/rofi"
        if not side and settings["barSlide"] and animated.is_file():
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
                environment["GENESIS_ROFI_SHAPE"] = f"{appearance[1]}:{appearance[2]}"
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
        rows = 9 if opacity_picker else max(3, min(16, int(settings["height"])))
        command += ["-wayland-layer", "top", "-no-click-to-exit", "-theme-str", f"""
window {{ location: {anchor}; anchor: {anchor}; width: {width}px;
         border: 0px; border-radius: @popup-{edge}-radius;
         height: {rows * 58 + 100}px; x-offset: 0px; y-offset: {0 if side else offset}px; }}
{shape}
mainbox {{ border: 0px; orientation: vertical; padding: 16px {30 if shape else 16}px; spacing: 12px;
          children: [ "inputbar", "message", "listview" ]; }}
inputbar {{ expand: false; background-color: @bg-hover; text-color: @fg; border: 0px; border-radius: @genesis-system-radius; }}
element {{ border: 0px; border-radius: @genesis-system-radius; }}
listview {{ lines: {rows}; }}
"""]
    os.execvpe(command[0], command, environment)


if len(sys.argv) == 1:
    print(json.dumps(defaults | (json.loads(state.read_text()) if state.exists() else {})))
elif sys.argv[1] in ("--launch", "--opacity"):
    launch(opacity_picker=sys.argv[1] == "--opacity")
else:
    settings = defaults | json.loads(sys.argv[1])
    position = settings["position"]
    if position not in ("center", "north", "south", "west", "east",
                        "northwest", "northeast", "southwest", "southeast", "bar", "slide-bottom"):
        raise ValueError("Invalid Rofi position")
    if position in ("bar", "slide-bottom"):
        position = "center"
    for key, low, high in (("radius", 0, 40), ("width", 420, 1600),
                           ("height", 3, 16), ("inset", 0, 80), ("border", 0, 6)):
        settings[key] = max(low, min(high, int(settings[key])))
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
    write(state, json.dumps(settings) + "\n")
    subprocess.run([sys.executable, str(root.parent / "waybar/configure.py"), "refresh"], check=False)
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "reload", "config-only"], check=True, stdout=subprocess.DEVNULL)
