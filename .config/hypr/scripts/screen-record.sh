#!/usr/bin/env bash
set -eu

runtime=${XDG_RUNTIME_DIR:-/tmp}
pidfile=$runtime/gsr.pid
exec 9>"$runtime/genesis-screen-record.lock"
flock 9

pid=$(cat "$pidfile" 2>/dev/null || true)
if [[ $pid =~ ^[0-9]+$ && $(cat "/proc/$pid/comm" 2>/dev/null) == gpu-screen-reco ]] && kill -0 "$pid" 2>/dev/null; then
    if [[ ${1:-toggle} != start ]]; then
        kill -INT "$pid"
    fi
    exit
fi
[[ ${1:-toggle} != stop ]] || exit 0

directory=$(xdg-user-dir VIDEOS 2>/dev/null || true)
directory=${directory:-$HOME/Videos}
mkdir -p "$directory"
monitor=$(hyprctl -j monitors | jq -r 'map(select(.focused))[0].name // "screen"')
output="$directory/$(date +%Y-%m-%d_%H-%M-%S_%N).mp4"
gpu-screen-recorder -w "$monitor" -f 60 -a default_output -o "$output" 9>&- </dev/null >"$runtime/genesis-screen-record.log" 2>&1 &
pid=$!
printf '%s\n' "$pid" > "$pidfile.tmp"
mv "$pidfile.tmp" "$pidfile"
