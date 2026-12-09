#!/usr/bin/env bash
# ~/.config/hypr/scripts/screenshot-area.sh
# Save / clipboard options come from Settings > Keybinds > Screenshots
# (state/screenshot.conf). Missing file or keys default to on.
conf="$HOME/.config/quickshell/state/screenshot.conf"
[[ -r $conf ]] && . "$conf"

stamp="$(date +%F_%H-%M-%S).png"
if [[ ${shot_area_save:-1} == 1 ]]; then
    dir="$HOME/Pictures/Screenshots"
    mkdir -p "$dir"
    file="$dir/$stamp"
else
    file="/tmp/shot-$stamp"
fi

result="$(mktemp)" || exit 1
trap 'unlink "$result"' EXIT
if SCREEN_REGION_RESULT="$result" qs -p "$HOME/.config/quickshell/screenregion" >/dev/null 2>&1; then
    geom="$(cat "$result")"
else
    palette="${XDG_CACHE_HOME:-$HOME/.cache}/43pr/quickshell-theme.json"
    bg="$(jq -r '.bg // empty' "$palette" 2>/dev/null)"
    accent="$(jq -r '.accent // empty' "$palette" 2>/dev/null)"
    [[ $bg =~ ^#[[:xdigit:]]{6}$ ]] || bg="#161b1b"
    [[ $accent =~ ^#[[:xdigit:]]{6}$ ]] || accent="#b8caca"
    geom="$(SLURP_NO_PYWAL=1 slurp -b "${bg}21" -c "$accent" -s '#00000000' -w 2 2>/dev/null)"
fi
re='^-?[0-9]+,-?[0-9]+ [1-9][0-9]*x[1-9][0-9]*$'

# Esc gives empty output; a bare click gives a zero-size region
if [[ ! $geom =~ $re ]]; then
    qs ipc call screenshot cancelled
    exit 0
fi

if grim -g "$geom" "$file"; then
    [[ ${shot_area_clip:-1} == 1 ]] && wl-copy --type image/png < "$file"
    qs ipc call screenshot notify "$file"
else
    qs ipc call screenshot cancelled
fi
