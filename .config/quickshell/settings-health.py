"""Read-only probes for the Genesis Settings health page."""
import json
import os
from pathlib import Path
import shutil
import subprocess


def probe(*command):
    try:
        result = subprocess.run(command, text=True, capture_output=True, timeout=2, check=False)
    except (OSError, subprocess.TimeoutExpired):
        return False, ""
    return result.returncode == 0, (result.stdout or result.stderr).strip()


def first_line(output, fallback):
    return output.splitlines()[0][:180] if output else fallback


def main():
    home = Path.home()
    config = Path(os.environ.get("XDG_CONFIG_HOME", home / ".config"))
    cache = Path(os.environ.get("XDG_CACHE_HOME", home / ".cache")) / "43pr"
    checks = []

    def add(name, healthy, detail):
        checks.append({"name": name, "healthy": bool(healthy), "detail": detail})

    ok, errors = probe("hyprctl", "configerrors")
    add("Hyprland", ok and not errors, first_line(errors, "Configuration loaded" if ok else "Compositor unavailable"))

    ok, version = probe("matugen", "--version")
    try:
        palette = json.loads((cache / "effective-palette.json").read_text())
        generated = bool(palette.get("qs_accent") and palette.get("qs_bg"))
    except (OSError, ValueError, AttributeError):
        generated = False
    add("Matugen", ok and generated, first_line(version, "Matugen unavailable")
        + (" · Palette generated" if generated else " · No generated palette"))

    ok, mode = probe("qs", "ipc", "call", "bar", "mode")
    if ok and mode == "waybar":
        running, _ = probe("pgrep", "-u", str(os.getuid()), "-x", "waybar")
        add("Status bar", running, "Waybar running" if running else "Waybar selected but stopped")
    elif ok and mode in {"43pr", "island"}:
        add("Status bar", True, {"43pr": "43PR bar active", "island": "Dynamic Island active"}[mode])
    else:
        add("Status bar", False, first_line(mode, "Bar service unavailable"))

    ok, mpd = probe("mpc", "status")
    add("MPD", ok, "Music library reachable" if ok else first_line(mpd, "MPD or mpc unavailable"))

    ok, brightness = probe("bash", str(config / "hypr/scripts/display-brightness.sh"), "-m")
    parts = brightness.split(",")
    add("Brightness", ok and len(parts) >= 5,
        f"{parts[3]} · {parts[0]}" if ok and len(parts) >= 5 else "No readable backlight")

    live, _ = probe("pgrep", "-u", str(os.getuid()), "-x", "mpvpaper")
    if live:
        add("Wallpaper", True, "mpvpaper running")
    elif shutil.which("awww"):
        ok, wallpaper = probe("awww", "query")
        add("Wallpaper", ok and bool(wallpaper), first_line(wallpaper, "No wallpaper reported by awww"))
    else:
        add("Wallpaper", False, "No active wallpaper backend found")

    print(json.dumps(checks))


if __name__ == "__main__":
    main()
