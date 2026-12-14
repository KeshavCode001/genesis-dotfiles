#!/usr/bin/env bash
set -euo pipefail

show_level() {
    if [[ "$1" =~ ^[0-9]{1,3}$ ]]; then
        qs ipc call levelindicator brightness "$1" >/dev/null 2>&1 || true
    fi
}

# Prefer a native backlight, then the ACPI device wired to the laptop panel.
device=
for path in /sys/class/backlight/*; do
    [[ -r "$path/type" ]] || continue
    if [[ $(< "$path/type") == raw ]]; then
        device=${path##*/}
        break
    fi
    [[ -n "$device" ]] || device=${path##*/}
    if [[ ${path##*/} == acpi_video1 ]]; then device=acpi_video1; fi
done
[[ -n "$device" ]] || exit 1

if [[ ${1:-} == step ]]; then
    path="/sys/class/backlight/$device"
    current=$(< "$path/actual_brightness")
    maximum=$(< "$path/max_brightness")
    target=$(( (current * 100 + maximum / 2) / maximum + $2 ))
    (( target >= 5 )) || target=5
    (( target <= 100 )) || target=100
    shift 2
    set -- -q set "$target%"
fi
if [[ ${1:-} == set || ( ${1:-} == -q && ${2:-} == set ) ]]; then
    brightnessctl -c backlight -d "$device" "$@"
    IFS=, read -r _ _ _ percent _ < <(brightnessctl -c backlight -d "$device" -m) || exit 0
    show_level "${percent%%%}"
else
    exec brightnessctl -c backlight -d "$device" "$@"
fi
