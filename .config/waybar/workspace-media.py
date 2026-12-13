#!/usr/bin/env python3
"""Report cover art and capture state to the Waybar workspace widget."""

from datetime import datetime
import hashlib
import os
from pathlib import Path
import re
import signal
import sys
import time
import subprocess
import tempfile
from urllib.parse import unquote, urlsplit


def art_path():
    players = subprocess.run(["playerctl", "-l"], text=True, capture_output=True,
                             timeout=1).stdout.splitlines()
    paused_art = ""
    for player in players:
        info = subprocess.run(
            ["playerctl", "--player", player, "metadata", "--format", "{{status}}\n{{mpris:artUrl}}"],
            text=True, capture_output=True, timeout=1,
        ).stdout.splitlines()
        if len(info) != 2:
            continue
        url = urlsplit(info[1])
        if info[0] != "Playing":
            if not paused_art and info[0] == "Paused" and url.scheme == "file":
                path = Path(unquote(url.path))
                if path.is_file():
                    paused_art = str(path)
            continue
        if url.scheme == "file":
            path = Path(unquote(url.path))
            return str(path) if path.is_file() else ""
        if url.scheme in ("http", "https"):
            cache = Path(os.getenv("XDG_CACHE_HOME") or Path.home() / ".cache") / "43pr/waybar/art"
            cache.mkdir(parents=True, exist_ok=True)
            target = cache / (hashlib.sha256(info[1].encode()).hexdigest() + ".img")
            if not target.exists():
                with tempfile.NamedTemporaryFile(dir=cache) as download:
                    result = subprocess.run(
                        ["curl", "--fail", "--silent", "--location", "--proto", "=http,https",
                         "--max-time", "2", "--max-filesize", "5000000", "-o", download.name, info[1]],
                        check=False, timeout=3,
                    )
                    if result.returncode or not Path(download.name).stat().st_size:
                        return ""
                    target.write_bytes(Path(download.name).read_bytes())
            return str(target)
    return paused_art


def gsr_state():
    runtime = Path(os.getenv("XDG_RUNTIME_DIR", "/tmp"))
    try:
        managed = (runtime / "gsr.pid").read_text().strip()
    except OSError:
        managed = ""
    processes = subprocess.run(["pgrep", "-x", "gpu-screen-reco"], capture_output=True,
                               text=True, timeout=1).stdout.splitlines()
    if managed in processes:
        processes.remove(managed)
        processes.insert(0, managed)
    for pid in processes:
        try:
            process = Path("/proc") / pid
            if process.stat().st_uid != os.getuid():
                continue
            args = (process / "cmdline").read_bytes().split(b"\0")
            if not args or Path(os.fsdecode(args[0])).name != "gpu-screen-recorder":
                continue
            stat = (process / "stat").read_text().rsplit(")", 1)[1].split()
            if stat[0] == "Z":
                continue
            stream = any(arg.startswith((b"rtmp://", b"rtmps://", b"srt://", b"rist://")) for arg in args)
            if pid != managed and not stream:
                continue
            uptime = float(Path("/proc/uptime").read_text().split()[0])
            elapsed = int(uptime - int(stat[19]) / os.sysconf("SC_CLK_TCK"))
            return ("stream" if stream else "record", max(0, elapsed), pid)
        except (OSError, IndexError, ValueError):
            continue
    return "", 0, ""


def obs_state():
    result = subprocess.run(["pgrep", "-xu", str(os.getuid()), "obs"],
                            capture_output=True, timeout=1)
    if result.returncode:
        return "", 0, ""
    uptime = float(Path("/proc/uptime").read_text().split()[0])
    starts = []
    for pid in result.stdout.decode().splitlines():
        try:
            stat = (Path("/proc") / pid / "stat").read_text().rsplit(")", 1)[1].split()
            starts.append(time.time() - uptime + int(stat[19]) / os.sysconf("SC_CLK_TCK"))
        except (OSError, ValueError, IndexError):
            continue
    if not starts:
        return "", 0, ""
    home = Path.home()
    paths = (home / ".config/obs-studio/logs",
             home / ".var/app/com.obsproject.Studio/config/obs-studio/logs")
    try:
        log = max((p for folder in paths for p in folder.glob("*.txt")),
                  key=lambda p: p.stat().st_mtime)
        created = datetime.strptime(log.stem, "%Y-%m-%d %H-%M-%S").timestamp()
        if created < min(starts) - 5:
            return "", 0, ""
        with log.open("rb") as stream:
            stream.seek(max(0, log.stat().st_size - 262144))
            tail = stream.read().decode(errors="replace")
    except (OSError, ValueError):
        return "", 0, ""
    active = {}
    for match in re.finditer(
        r"^(\d\d:\d\d:\d\d)\.\d+: .*?\b(Recording|Streaming) (Start|Stop)\b",
        tail, re.MULTILINE | re.IGNORECASE,
    ):
        stamp, output, action = match.groups()
        output = output.lower()
        if action.lower() == "start":
            active[output] = stamp
        else:
            active.pop(output, None)
    output = next((name for name in ("streaming", "recording") if name in active), "")
    if not output:
        return "", 0, ""
    now = datetime.now()
    start = datetime.strptime(active[output], "%H:%M:%S").time()
    elapsed = (now - datetime.combine(now.date(), start)).seconds
    return ("stream" if output == "streaming" else "record", elapsed, "")


if __name__ == "__main__":
    if len(sys.argv) == 3 and sys.argv[1] == "--stop":
        pid = sys.argv[2]
        state = gsr_state()
        if pid.isdecimal() and state[2] == pid:
            try:
                os.kill(int(pid), signal.SIGINT)
            except ProcessLookupError:
                pass
        sys.exit()
    try:
        capture = gsr_state()
        if not capture[0]:
            capture = obs_state()
    except (OSError, ValueError, subprocess.SubprocessError):
        capture = "", 0, ""
    try:
        artwork = art_path()
    except (OSError, ValueError, subprocess.SubprocessError):
        artwork = ""
    print("\t".join((*map(str, capture), artwork.replace("\t", "").replace("\n", ""))))
