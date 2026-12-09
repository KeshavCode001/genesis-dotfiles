#!/usr/bin/env python3
import argparse
import re
import tempfile
from pathlib import Path

parser = argparse.ArgumentParser(description="Resize the RMPC Queue layout")
parser.add_argument("lyrics", type=int, help="lyrics width in percent")
parser.add_argument("queue", type=int, help="queue width in percent")
parser.add_argument("art", type=int, help="album art column width in percent")
parser.add_argument("visualizer", nargs="?", type=int, help="visualizer height in rows; omit to fill the space below album art")
sizes = parser.parse_args()
widths = (sizes.lyrics, sizes.queue, sizes.art)
if min(widths) < 10 or sum(widths) != 100:
    parser.error("widths must total 100 and each must be at least 10")
if sizes.visualizer is not None and not 3 <= sizes.visualizer <= 30:
    parser.error("visualizer height must be between 3 and 30 rows")

config = Path(__file__).with_name("config.ron").resolve()
original = config.read_text()
start = original.index('name: "Queue"')
end = original.index('name: "Directories"', start)
layout = original[start:end]
fields = [r'borders: "ALL", border_symbols: Rounded, pane: Pane\(Lyrics\)',
          r'borders: "ALL", border_symbols: Rounded, pane: Pane\(Queue\)',
          r'pane: Split\(\s*direction: Vertical',
          r'borders: "ALL", border_symbols: Rounded, pane: Pane\(Cava\)']
for field, size in zip(fields, (*[f"{width}%" for width in widths], str(sizes.visualizer) if sizes.visualizer is not None else "100%")):
    layout, count = re.subn(r'(size: ")\d+%?(", ' + field + r')', rf'\g<1>{size}\g<2>', layout)
    if count != 1:
        parser.error("the Queue layout no longer matches the expected panes")

with tempfile.NamedTemporaryFile(mode="w", dir=config.parent, delete=False) as temporary:
    temporary.write(original[:start] + layout + original[end:])
Path(temporary.name).replace(config)
