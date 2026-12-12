#!/usr/bin/env bash
set -euo pipefail

show_level() {
    if [[ "$1" =~ ^[0-9]{1,3}$ ]]; then
        qs ipc call levelindicator brightness "$1" >/dev/null 2>&1 || true
    fi
}

# Use the compositor when this laptop only exposes ACPI backlight controls.
device=
native=false
for path in /sys/class/backlight/*; do
    [[ -r "$path/type" ]] || continue
    if [[ $(< "$path/type") == raw ]]; then
        device=${path##*/}
        native=true
        break
    fi
    [[ -n "$device" ]] || device=${path##*/}
    if [[ ${path##*/} == acpi_video1 ]]; then device=acpi_video1; fi
done
[[ -n "$device" ]] || exit 1

if ! "$native" && [[ "$device" == acpi_video* ]]; then
    cache="${XDG_CACHE_HOME:-$HOME/.cache}/43pr"
    mkdir -p "$cache"
    exec 9>"$cache/display-brightness.lock"
    flock 9
    state="$cache/display-brightness"
    current=100
    if [[ -r "$state" ]]; then current=$(< "$state"); fi
    case ${1:-} in
        -m) printf 'hyprland,backlight,%s,%s%%,100\n' "$current" "$current"; exit ;;
        step) target=$((current + $2)) ;;
        *)
            while [[ ${1:-} == -q ]]; do shift; done
            [[ ${1:-} == set && ${2:-} =~ ^([0-9]{1,3})%$ ]] || exit 2
            target=$((10#${BASH_REMATCH[1]}))
            ;;
    esac
    (( target >= 5 )) || target=5
    (( target <= 100 )) || target=100

    base="$HOME/.config/hypr/scripts/screen-sharpen.frag"
    shader="$base"
    if (( target < 100 )); then
        shader="$cache/screen-brightness-$target.frag"
        tmp=$(mktemp "$cache/brightness.XXXXXX")
        sed "s/0.0, 1.0), center.a/0.0, 1.0) * (${target}.0 \/ 100.0), center.a/" "$base" > "$tmp"
        mv "$tmp" "$shader"
    fi
    result=$(hyprctl eval "hl.config({decoration={screen_shader=[=[$shader]=]}})")
    [[ "$result" == ok ]] || { printf '%s\n' "$result" >&2; exit 1; }
    printf '%s\n' "$target" > "$state"
    flock -u 9
    show_level "$target"
    exit
fi

if [[ ${1:-} == step ]]; then
    path="/sys/class/backlight/$device"
    current=$(< "$path/actual_brightness")
    maximum=$(< "$path/max_brightness")
    target=$(( (current * 100 + maximum / 2) / maximum + $2 ))
    (( target >= 1 )) || target=1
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
