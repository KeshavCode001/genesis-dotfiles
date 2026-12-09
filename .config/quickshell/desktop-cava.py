#!/usr/bin/env python3
"""Run the desktop spectrum capture with the selected frame rate."""
import ctypes
import os
import re
import signal
import sys
from pathlib import Path


def main():
    # Stop capture when Quickshell exits, including after an abrupt restart.
    parent = os.getppid()
    libc = ctypes.CDLL(None, use_errno=True)
    if libc.prctl(1, signal.SIGTERM, 0, 0, 0) != 0:
        raise OSError(ctypes.get_errno(), "Could not set Cava parent-death signal")
    if parent == 1 or os.getppid() != parent:
        return
    fps = max(5, min(144, int(sys.argv[1])))
    bars = max(4, min(512, int(sys.argv[2]))) if len(sys.argv) > 2 else 512
    template = Path(__file__).with_suffix(".conf").read_text()
    config, count = re.subn(r"^framerate\s*=.*$", f"framerate = {fps}", template, flags=re.M)
    if count != 1:
        raise ValueError("Expected one framerate setting in desktop-cava.conf")

    config = re.sub(r"^bars\s*=.*$", f"bars = {bars}", config, flags=re.M)

    # Cava reopens its configuration on reload. Keep it available for the
    # lifetime of the process without a temporary file that needs cleanup.
    fd = os.memfd_create("desktop-cava.conf", 0)
    with os.fdopen(os.dup(fd), "w") as stream:
        stream.write(config)
    os.lseek(fd, 0, os.SEEK_SET)
    os.set_inheritable(fd, True)
    os.execvp("cava", ["cava", "-p", f"/proc/self/fd/{fd}"])


if __name__ == "__main__":
    main()
