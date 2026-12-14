#!/usr/bin/env bash
set -euo pipefail

target=${2:-/var/lib/43pr-sddm}
wallpaper=${1:-"${XDG_CACHE_HOME:-$HOME/.cache}/43pr/rofi-wallpaper"}
[[ -f "$wallpaper" && -r "$wallpaper" ]] || exit 0
wallpaper=$(realpath -- "$wallpaper")
if [[ $# -lt 2 ]]; then
    hypr="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
    mkdir -p -- "$hypr"
    lock_stage=$(mktemp -d "$hypr/.lock-wallpaper.XXXXXX")
    trap 'unlink "$lock_stage/wallpaper" 2>/dev/null || true; rmdir -- "$lock_stage"' EXIT
    ln -s -- "$wallpaper" "$lock_stage/wallpaper"
    mv -fT -- "$lock_stage/wallpaper" "$hypr/lock_wallpaper"
    rmdir -- "$lock_stage"
    trap - EXIT
fi
[[ -d "$target" && -w "$target" ]] || exit 0

temp=$(mktemp "$target/.wallpaper.XXXXXX")
trap 'rm -f -- "$temp"' EXIT
magick "${wallpaper}[0]" -auto-orient -resize '2560x2560>' \
    -background black -alpha remove -alpha off -strip -quality 90 "jpeg:$temp"
chmod 644 "$temp"
mv -fT -- "$temp" "$target/wallpaper.jpg"
