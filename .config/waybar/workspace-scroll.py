#!/usr/bin/env python3
"""Forward the compositor's Ctrl-scroll binding to the bar under the cursor."""
import hashlib
import json
import os
from pathlib import Path
import socket
import subprocess


def query(name):
    return json.loads(subprocess.check_output(["hyprctl", "-j", name], timeout=1))


def main():
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    signature = os.environ["HYPRLAND_INSTANCE_SIGNATURE"]
    path = runtime / f"genesis-waybar-{signature}.sock"
    if len(os.fsencode(path)) >= 104:
        digest = hashlib.sha256(signature.encode()).hexdigest()[:16]
        path = runtime / f"genesis-waybar-{digest}.sock"
    if not path.exists():
        return
    cursor = query("cursorpos")
    x, y = cursor["x"], cursor["y"]
    layers = query("layers")
    for monitor in query("monitors"):
        levels = layers.get(monitor["name"], {}).get("levels", {})
        for layer in (entry for group in levels.values() for entry in group):
            if (layer["namespace"] == "waybar" and
                    layer["x"] <= x < layer["x"] + layer["w"] and
                    layer["y"] <= y < layer["y"] + layer["h"]):
                message = f"{monitor['x']} {monitor['y']} {x - layer['x']} {y - layer['y']}"
                with socket.socket(socket.AF_UNIX, socket.SOCK_DGRAM) as client:
                    client.sendto(message.encode(), str(path))
                return


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, KeyError, subprocess.SubprocessError):
        pass
