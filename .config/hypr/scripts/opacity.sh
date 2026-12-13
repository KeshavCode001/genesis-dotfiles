#!/bin/bash
# Accept a percentage directly or open the configured Rofi selector.
if (( $# > 0 )); then
    choice=$1
else
    hub="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/state/hub.json"
    current=$(jq -r '(.themeType // "minimal") as $type
        | (.themeOverrides[$type].opacity // (if $type == "terminal" then 0.97 elif $type == "sekai" then 0.9 else 1 end))
        | (. * 100 | round)' "$hub" 2>/dev/null) || current=100
    choice=$(printf '%s\n' 100% 90% 80% 70% 60% 50% 40% 30% 20% "$current%" |
        sort -nr -u | GENESIS_OPACITY_CURRENT="$current%" python3 "$HOME/.config/rofi/settings.py" --opacity) || exit 0
fi

[[ -n "$choice" ]] || exit 0

if [[ "$choice" == *$'\t'* ]]; then
    typed=${choice%%$'\t'*}
    choice=${choice#*$'\t'}
    if [[ "$typed" =~ ^([2-9]|10)$ ]]; then choice=$typed; fi
fi
percent=${choice%%%}
if [[ "$choice" =~ ^([2-9]|10)$ ]]; then percent=$((choice * 10)); fi
[[ $percent =~ ^([2-9][0-9]|100)$ ]] || exit 1
opacity=$(awk -v percent="$percent" 'BEGIN { printf "%.2f", percent / 100 }')
alpha=$(printf '%02X' "$(((percent * 255 + 50) / 100))")

sync_hub=1
if rg -q '"qsOpacityFollow"\s*:\s*false' "$HOME/.config/quickshell/state/performance.json" 2>/dev/null; then
    sync_hub=0
fi

if ! qs ipc call theme pickWindowOpacity "$percent" "$sync_hub" >/dev/null 2>&1; then
    python3 "$HOME/.config/waybar/configure.py" pick-opacity "$opacity" "$sync_hub" || exit
fi

if [[ "$sync_hub" == 1 && -f "$HOME/.config/rofi/colors.rasi" ]]; then
    sed -i -E "s/(bg:[[:space:]]*#[0-9A-Fa-f]{6})([0-9A-Fa-f]{2})?;/\1$alpha;/" "$HOME/.config/rofi/colors.rasi"
fi
