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


def apply_application_list(command):
    command += ["-no-show-icons", "-theme-str", (root / "applications.rasi").read_text()]


def launch(mode):
    opacity_picker = mode == "--opacity"
    clipboard = mode == "--clipboard"
    settings = defaults | (json.loads(state.read_text()) if state.exists() else {})
    position = settings["position"]
    command = ["rofi", "-dmenu", "-p", "", "-format", "f\ts"] if opacity_picker else ["rofi", "-show", "drun"]
    if clipboard:
        command = ["rofi", "-dmenu", "-p", ""]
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
    try:
        hub = json.loads((root.parent / "quickshell/state/hub.json").read_text())
    except (OSError, ValueError):
        hub = {}
    profile = hub.get("themeType")
    opacity = hub.get("themeOverrides", {}).get("terminal", {}).get("opacity", 0.97)
    opacity = max(0.2, min(1, opacity)) if type(opacity) in (int, float) else 0.97
    terminal_background = f"#080808{round(opacity * 255):02x}"
    if opacity_picker:
        current = os.environ.get("GENESIS_OPACITY_CURRENT", "")
        command += ["-theme", str(root / "terminal.rasi"), "-select", current,
                    "-theme-str", """
window { width: 360px; }
mainbox { children: [textbox-opacity-title, inputbar, listview]; }
inputbar { children: [entry]; }
entry { placeholder: "Type 2–10, then Enter"; }
textbox-opacity-title {
    str: "Window opacity";
    expand: false;
    background-color: #111111;
    text-color: @accent;
    padding: 10px 12px;
}
listview { columns: 1; lines: 4; scrollbar: true; }
scrollbar { width: 3px; handle-width: 3px; handle-color: @accent-soft; }
element selected.normal, element selected.active { background-color: #202020; }
element { children: [element-text]; padding: 10px; }
element-text { horizontal-align: 0.5; }
"""]
        if profile == "terminal":
            command += ["-theme-str", f"window {{ background-color: {terminal_background}; }}"]
        os.execvpe(command[0], command, environment)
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
            apply_application_list(command)
        os.execvpe(command[0], command, environment)
    if clipboard:
        os.execvpe(command[0], command, environment)
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    bar_path = cache / "43pr/waybar/config.json"
    bar = json.loads(bar_path.read_text()) if bar_path.exists() else {}
    bar_state = root.parent / "quickshell/state/waybar.json"
    if (position != "slide-bottom" and bar_state.is_file()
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
        rows = max(3, min(16, int(settings["height"])))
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
    apply_application_list(command)
    os.execvpe(command[0], command, environment)


if len(sys.argv) == 1:
    print(json.dumps(defaults | (json.loads(state.read_text()) if state.exists() else {})))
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
