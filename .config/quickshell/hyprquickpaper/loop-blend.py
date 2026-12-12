"""Prepare a cached video with a short crossfade into its repeat point."""
import re
import subprocess
import sys
from pathlib import Path

source, output, tail, *ffmpeg = sys.argv[1:]
result = subprocess.run([*ffmpeg, "-hide_banner", "-i", source], capture_output=True, text=True)
duration_match = re.search(r"Duration: (\d+):(\d+):(\d+(?:\.\d+)?)", result.stderr)
fps_match = re.search(r"Stream .*Video:.*?([\d.]+) fps", result.stderr)
if not duration_match or not fps_match:
    sys.exit("Could not read video timing")

hours, minutes, seconds = map(float, duration_match.groups())
duration = hours * 3600 + minutes * 60 + seconds
fps = float(fps_match[1])
frames = round(duration * fps)
fade_frames = min(round(fps * 0.32), frames // 8)
if fade_frames < 2:
    sys.exit("Video is too short to blend")
tail_start = frames - min(round((float(tail) or 5) * fps), frames // 2)
fade = fade_frames / fps
loop_start = (tail_start + fade_frames) / fps
temporary = Path(output + ".tmp.mp4")
normalize = f"fps={fps},scale=trunc(iw/2)*2:trunc(ih/2)*2,setsar=1,format=yuv420p"
try:
    subprocess.run([
        *ffmpeg, "-nostdin", "-loglevel", "error", "-y", "-threads", "2", "-i", source,
        "-ss", str(tail_start / fps), "-threads", "2", "-i", source,
        "-filter_complex_threads", "1", "-filter_complex",
        f"[0:v]{normalize}[main];[1:v]{normalize},trim=end_frame={fade_frames + 2},setpts=PTS-STARTPTS[head];"
        f"[main][head]xfade=transition=fade:duration={fade:.6f}:offset={(frames - fade_frames) / fps:.6f}[out]",
        "-map", "[out]", "-frames:v", str(frames), "-an", "-c:v", "libx264",
        "-preset", "ultrafast", "-crf", "18", "-threads", "3",
        "-force_key_frames", f"{loop_start:.6f}", str(temporary),
    ], check=True, timeout=300)
    temporary.replace(output)
finally:
    temporary.unlink(missing_ok=True)
print(f"{loop_start:.6f} {(frames - 1) / fps:.6f}")
