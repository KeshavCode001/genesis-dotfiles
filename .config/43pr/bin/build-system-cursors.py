#!/usr/bin/env python3
"""Build a Matugen-accented Hyprcursor theme from the installed Bibata artwork."""
import os
import re
import subprocess
import sys
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile

BLACK = re.compile(r'\b(fill|stroke)="(?:#000000|black)"', re.I)
WHITE = re.compile(r'\b(fill|stroke)="(?:#ffffff|white)"', re.I)
CURSOR_SIZE = 22
BORDER_SIZE = 3
DRAWABLE = re.compile(r'<(?:path|circle|rect)\b[^>]+>')
SVG_END = re.compile(r"</svg>\s*$")
PAINT = re.compile(r'\s+(?:fill|stroke|stroke-width|stroke-opacity|stroke-linejoin|stroke-linecap)="[^"]*"')


def restyle(svg, accent):
    start = svg.index(">", svg.index("<svg")) + 1
    header = svg[:start]
    artwork = SVG_END.sub("", svg[start:])
    color = WHITE if WHITE.search(artwork) else BLACK
    viewbox_width = float(re.search(r'viewBox="[^ ]+ [^ ]+ ([^ ]+)', header)[1])
    width = BORDER_SIZE * viewbox_width / CURSOR_SIZE

    def trace(match):
        tag = match[0]
        if not color.search(tag):
            return tag if color is BLACK else ""
        closing = "/>" if tag.endswith("/>") else ">"
        geometry = PAINT.sub("", tag[:-len(closing)])
        return (
            f'{geometry} fill="none" stroke="{accent}" stroke-width="{width:g}"'
            f' stroke-opacity="1" stroke-linejoin="round" stroke-linecap="round"{closing}'
        )

    outline = DRAWABLE.sub(trace, artwork)
    if color is BLACK:
        return header + outline + "</svg>"

    fill = BLACK.sub(lambda m: f'{m[1]}="none"', artwork)
    return (
        header
        + '<defs><filter id="genesis-fill-softness" x="-50%" y="-50%" width="200%" height="200%">'
        + '<feGaussianBlur stdDeviation="18"/></filter></defs>'
        + '<g opacity="0.15" filter="url(#genesis-fill-softness)">' + fill + '</g>'
        + outline + '</svg>'
    )


def main(accent):
    if not re.fullmatch(r"#[0-9a-fA-F]{6}", accent):
        raise ValueError("Expected a six-digit accent color")

    icons = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share")) / "icons"
    source = icons / "Bibata-Modern-Ice" / "hyprcursors"
    archives = sorted(source.glob("*.hlc"))
    if not archives:
        return
    theme = icons / "Genesis-Glass"
    cursors = theme / "hyprcursors"
    cursors.mkdir(parents=True, exist_ok=True)
    for path in archives:
        output = cursors / path.name
        temporary = output.with_suffix(".tmp")
        with ZipFile(path) as original, ZipFile(temporary, "w", ZIP_DEFLATED) as changed:
            for name in original.namelist():
                data = original.read(name)
                if name.endswith(".svg"):
                    data = restyle(data.decode(), accent).encode()
                changed.writestr(name, data)
        temporary.replace(output)
    (theme / "manifest.hl").write_text(
        "name = Genesis-Glass\ndescription = Matugen-accented translucent Bibata cursors\n"
        "version = 1.0\ncursors_directory = hyprcursors\n"
    )
    if os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        subprocess.run(["hyprctl", "setcursor", "Genesis-Glass", str(CURSOR_SIZE)], check=True, timeout=5)


if __name__ == "__main__":
    main(sys.argv[1])
