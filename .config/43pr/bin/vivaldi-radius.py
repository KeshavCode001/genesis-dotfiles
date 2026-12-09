"""Sync Vivaldi's native Theme Editor rounding after the profile is released."""
import json
import os
import runpy
import socket
import sys
import tempfile
import time
from pathlib import Path


def profile_busy(root):
    try:
        host, pid = os.readlink(root / "SingletonLock").rsplit("-", 1)
        if host != socket.gethostname():
            return True
        os.kill(int(pid), 0)
        return True
    except (FileNotFoundError, ProcessLookupError):
        return False
    except (OSError, ValueError):
        return True


def update(path, radius):
    original = path.read_bytes()
    prefs = json.loads(original)
    themes = prefs.get("vivaldi", {}).get("themes", {})
    selected = themes.get("current")
    active = {selected} if selected else {"Vivaldi1", "Vivaldi2"}
    changed = False
    for group in ("system", "user"):
        for theme in themes.get(group, []):
            if theme.get("id") in active and theme.get("radius") != radius:
                theme["radius"] = radius
                changed = True
    if not changed:
        return
    with tempfile.NamedTemporaryFile(mode="w", dir=path.parent, delete=False) as output:
        temporary = Path(output.name)
        json.dump(prefs, output, ensure_ascii=False, separators=(",", ":"))
    try:
        if not profile_busy(path.parent.parent) and path.read_bytes() == original:
            temporary.replace(path)
    finally:
        temporary.unlink(missing_ok=True)


if __name__ == "__main__":
    config = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config")
    for root in (config / "vivaldi", config / "vivaldi-snapshot"):
        if not root.is_dir():
            continue
        if "--before-launch" in sys.argv and profile_busy(root):
            continue
        while profile_busy(root):
            time.sleep(0.25)
        style = runpy.run_path(str(Path(__file__).with_name("app_themes.py")))
        radius = min(14, style["current_app_style"](config)[1]) or -1
        for profile in (root / "Default", *root.glob("Profile *")):
            if (profile / "Preferences").is_file():
                update(profile / "Preferences", radius)
