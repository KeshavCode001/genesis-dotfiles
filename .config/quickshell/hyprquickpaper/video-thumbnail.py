#!/usr/bin/env python3
"""Print a cached thumbnail URL for a local video wallpaper."""
import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from urllib.parse import unquote, urlsplit


def thumbnail(url):
    source = Path(unquote(urlsplit(url).path)).resolve(strict=True)
    info = source.stat()
    key = hashlib.sha256(os.fsencode(f"{source}:{info.st_size}:{info.st_mtime_ns}")).hexdigest()
    cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
    directory = cache / "43pr" / "video-thumbnails"
    target = directory / f"{key}.jpg"
    if not target.is_file():
        directory.mkdir(parents=True, exist_ok=True)
        runtime = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
        runtime = runtime / "genesis-wallpaper-runtime" / "usr"
        with tempfile.TemporaryDirectory(dir=directory) as temporary:
            frame = Path(temporary) / "frame.jpg"
            args = ["-nostdin", "-loglevel", "error", "-i", str(source), "-an",
                    "-vf", "scale=480:300:force_original_aspect_ratio=decrease,thumbnail=12",
                    "-frames:v", "1", "-update", "1", "-y", str(frame)]
            result = subprocess.run(["ffmpeg", *args], stderr=subprocess.DEVNULL, timeout=12)
            if result.returncode and (runtime / "bin/ffmpeg").is_file():
                subprocess.run([str(runtime / "bin/ffmpeg"), *args],
                               env={**os.environ, "LD_LIBRARY_PATH": str(runtime / "lib")},
                               stderr=subprocess.DEVNULL, check=True, timeout=12)
            if frame.is_file() and frame.stat().st_size:
                frame.replace(target)
    if target.is_file():
        return target.as_uri()
    return ""


if __name__ == "__main__":
    try:
        if sys.argv[1] == "--folder":
            folder = Path(unquote(urlsplit(sys.argv[2]).path))
            previews = {}
            for entry in folder.iterdir():
                if entry.suffix.lower() in {".mp4", ".webm", ".mkv", ".mov"} and entry.is_file():
                    try:
                        previews[entry.name] = thumbnail(entry.as_uri())
                    except (OSError, subprocess.SubprocessError):
                        continue
            print(json.dumps(previews))
        else:
            print(thumbnail(sys.argv[1]))
    except (OSError, subprocess.SubprocessError):
        sys.exit(1)
