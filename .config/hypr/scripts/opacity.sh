#!/bin/bash
# Accept a percentage directly or open the configured Rofi selector.
if (( $# > 0 )); then
    choice=$1
else
    choice=$(printf '%s\n' 100% 90% 80% 70% 60% 50% 40% 30% 20% |
        python3 "$HOME/.config/rofi/settings.py" --opacity) || exit 0
fi

percent=${choice%%%}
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
