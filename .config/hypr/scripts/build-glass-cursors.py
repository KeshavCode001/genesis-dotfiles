#!/usr/bin/env python3
"""Restyle the installed Bibata XCursor theme while preserving all frames."""
import math
import struct
from pathlib import Path

icons = Path.home() / ".local/share/icons"
source = icons / "Bibata-Modern-Ice" / "cursors"
destination = icons / "Genesis-Glass"


def restyle(data):
    frames = bytearray(data)
    magic, header_size, _, count = struct.unpack_from("<4sIII", data)
    if magic != b"Xcur":
        raise ValueError("Expected an XCursor file")

    for index in range(count):
        chunk_type, size, offset = struct.unpack_from("<III", data, header_size + 12 * index)
        if chunk_type != 0xFFFD0002:
            continue
        chunk_size, _, _, _, width, height, *_ = struct.unpack_from("<9I", data, offset)
        start = offset + chunk_size
        alpha = data[start + 3:start + 4 * width * height:4]
        # The black rim stays crisp, then feathers into a translucent fill.
        rim = max(0.8, size / 26)
        feather = max(0.8, size / 22)
        radius = math.ceil(rim + feather)
        neighbors = [
            (math.hypot(dx, dy), dx, dy)
            for dx in range(-radius, radius + 1)
            for dy in range(-radius, radius + 1)
            if 0 < math.hypot(dx, dy) < rim + feather + 0.5
        ]
        neighbors.sort()

        for pixel, coverage in enumerate(alpha):
            if not coverage:
                continue
            y, x = divmod(pixel, width)
            distance = rim + feather
            for length, dx, dy in neighbors:
                nx, ny = x + dx, y + dy
                if not (0 <= nx < width and 0 <= ny < height) or alpha[ny * width + nx] < 128:
                    distance = length - 0.5
                    break
            fill = min(1, max(0, (distance - rim) / feather))
            fill = fill * fill * (3 - 2 * fill)
            opacity = round(coverage * (1 - 0.17 * fill))
            shade = round(opacity * 0.97 * fill)
            position = start + 4 * pixel
            frames[position:position + 4] = bytes((shade, shade, shade, opacity))
    return frames


def main():
    entries = list(source.iterdir())
    cursors = destination / "cursors"
    cursors.mkdir(parents=True, exist_ok=True)
    for entry in entries:
        output = cursors / entry.name
        if entry.is_symlink():
            output.unlink(missing_ok=True)
            output.symlink_to(entry.readlink())
        else:
            output.write_bytes(restyle(entry.read_bytes()))
    (destination / "index.theme").write_text("[Icon Theme]\nName=Genesis Glass\nInherits=Bibata-Modern-Ice\n")


if __name__ == "__main__":
    main()
