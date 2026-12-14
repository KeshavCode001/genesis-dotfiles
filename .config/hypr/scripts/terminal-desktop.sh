#!/usr/bin/env bash
set -euo pipefail

# Start TermOS only through an explicit desktop launch action.
[[ ${1:-} == --open ]] || exit 0

style=$(qs ipc call theme themeTypeName 2>/dev/null || true)
if [[ "$style" == minimal || "$style" == sekai ]]; then
    exec qs ipc call theme setThemeType terminal
fi

qs ipc call settings hide >/dev/null 2>&1 || true

window_class=io.genesis.termos
address=$(hyprctl clients -j | jq -r --arg class "$window_class" \
    'first(.[] | select(.class == $class) | .address) // empty')
if [[ "$address" =~ ^0x[[:xdigit:]]+$ ]]; then
    exec hyprctl dispatch "hl.dsp.focus({ window = \"address:$address\" })"
fi

hub="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/state/hub.json"
font_size=$(jq -r '.themeOverrides.terminal.termosFontSize // 15
    | if type == "number" and . >= 9 and . <= 22 then . else 15 end' "$hub" 2>/dev/null) || font_size=15

exec kitty --class "$window_class" --start-as fullscreen \
    -o "font_size=$font_size" -o linux_display_server=wayland -o background_opacity=1 \
    -o window_padding_width=0 -o cursor_trail=0 \
    "$HOME/.local/bin/genesis-termos"
