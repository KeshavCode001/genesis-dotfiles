#!/usr/bin/env bash
# Draw the wallpaper recorded by theme.py (set by the installer or the picker).
state="${XDG_STATE_HOME:-$HOME/.local/state}/43pr/state.json"

img="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("wallpaper",""))' "$state" 2>/dev/null)"

# Wait for the awww daemon to be ready (up to ~5s)
for _ in {1..20}; do
    awww query >/dev/null 2>&1 && break
    sleep 0.25
done

terminal_wallpaper="${XDG_CONFIG_HOME:-$HOME/.config}/hypr/scripts/terminal-wallpaper.sh"
if bash "$terminal_wallpaper" check && bash "$terminal_wallpaper" restore; then
    exit 0
fi

if IFS= read -r selected < "$HOME/.cache/43pr/last-wallpaper" && [[ -f "$selected" ]]; then
    bash "$HOME/.config/quickshell/hyprquickpaper/commands.sh" "$selected" none 0 restore && exit 0
fi

[[ -f "$img" ]] || exit 0
if awww img "$img" -t none; then
    bash "$HOME/.config/hypr/scripts/sddm-wallpaper.sh" "$img"
fi
