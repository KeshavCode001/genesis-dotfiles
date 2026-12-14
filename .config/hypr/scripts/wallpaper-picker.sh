#!/usr/bin/env bash
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
picker="$config/quickshell/hyprquickpaper"
apply_wallpaper() {
    transition=outer
    duration=0.6
    if [[ -r "$picker/settings.json" ]]; then
        transition=$(jq -r '.transition // "outer"' "$picker/settings.json") || transition=outer
        duration=$(jq -r '.transitionDuration // 0.6' "$picker/settings.json") || duration=0.6
    fi
    exec bash "$picker/commands.sh" "$1" "$transition" "$duration" select "${2:-original}" "${3:-0}" "${4:-0}" "${5:-0}" "${6:-5}" "${7:-match}" "${8:-standard}"
}

terminal_wallpaper="$config/hypr/scripts/terminal-wallpaper.sh"
if bash "$terminal_wallpaper" check; then
    case "${1:-}" in
        --rofi) exec bash "$terminal_wallpaper" rofi ;;
        --apply|--asura) exec bash "$terminal_wallpaper" select "$2" ;;
        --desktop-zoom|--zoom) exit 0 ;;
    esac
fi

case "${1:-}" in
    --apply) apply_wallpaper "$2" ;;
    --asura) apply_wallpaper "$2" "${3:-original}" "${4:-0}" "${5:-0}" "${6:-0}" "${7:-5}" "${8:-match}" "${9:-standard}" ;;
    --desktop-zoom)
        cursor=$(hyprctl -j cursorpos) || exit 1
        monitors=$(hyprctl -j monitors) || exit 1
        workspaces=$(jq -c --argjson p "$cursor" 'first(.[] |
            (.transform % 2 == 1) as $rotated |
            select($p.x >= .x and $p.y >= .y and
                $p.x < .x + ((if $rotated then .height else .width end) / .scale) and
                $p.y < .y + ((if $rotated then .width else .height end) / .scale)) |
            [.activeWorkspace.id, .specialWorkspace.id] | map(select(. != null))) // []' <<< "$monitors") || exit 1
        hyprctl -j clients | jq -e --argjson p "$cursor" --argjson ws "$workspaces" '
            ($ws | length) > 0 and
            (any(.[]; .workspace.id as $id | .mapped and (.hidden | not)
                and ($ws | index($id)) != null
                and $p.x >= .at[0] and $p.y >= .at[1]
                and $p.x < .at[0] + .size[0] and $p.y < .at[1] + .size[1]) | not)' >/dev/null || exit 0
        exec bash "$0" --zoom "$2"
        ;;
    --zoom)
        [[ "$2" == 10 || "$2" == -10 ]] || exit 2
        exec bash "$picker/commands.sh" "" none 0 zoom "$2"
        ;;
    --transition)
        case "$2" in
            none|fade|wipe|wave|grow|outer) ;;
            *) exit 2 ;;
        esac
        state="$picker/settings.json"
        tmp=$(mktemp "$picker/.settings.XXXXXX")
        if jq --arg transition "$2" '.transition = $transition' "${state}" > "$tmp"; then
            mv -f -- "$tmp" "$state"
        else
            rm -f -- "$tmp"
            exit 1
        fi
        exit 0
        ;;
    --rofi) ;;
    "") if bash "$config/quickshell/upstream/launch.sh" menu wallpapers; then exit 0; fi ;;
    *) exit 2 ;;
esac

if bash "$terminal_wallpaper" check; then
    notify-send "Wallpaper picker" "Genesis menus unavailable. Retry after Quickshell starts."
    exit 1
fi

wallpaper_dir=$(jq -r '.wallpaper_path // "$HOME/Pictures/Wallpapers"' "$picker/config.json")
wallpaper_dir=${wallpaper_dir//\$HOME/$HOME}
if [[ ! -d "$wallpaper_dir" ]]; then
    notify-send "Wallpaper picker" "Wallpaper folder not found: $wallpaper_dir"
    exit 1
fi

mapfile -d '' -t wallpapers < <(
    find -L "$wallpaper_dir" -maxdepth 1 -type f \
        \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \
           -o -iname '*.gif' -o -iname '*.mp4' -o -iname '*.mkv' -o -iname '*.webm' \
           -o -iname '*.mov' \) -printf '%T@ %p\0' |
        sort -z -nr | cut -z -d ' ' -f 2-
)
if (( ${#wallpapers[@]} == 0 )); then
    notify-send "Wallpaper picker" "No wallpapers found in $wallpaper_dir"
    exit 1
fi

rows() {
    local path icon name
    for path in "${wallpapers[@]}"; do
        name=${path##*/}
        icon=$path
        case "${path,,}" in
            *.mp4|*.mkv|*.webm|*.mov) icon=video-x-generic ;;
        esac
        printf '%s\0icon\x1f%s\n' "${name//$'\n'/ }" "${icon//$'\n'/ }"
    done
}

picker_theme='mode-switcher { enabled: false; } entry { placeholder: "Search wallpapers"; } element-icon { size: 52px; } listview { lines: 6; }'
picker_args=()
if [[ -r "$HOME/.cache/43pr/rofi-glass-picker.rasi" ]]; then
    picker_args=(-theme-str '@import "~/.cache/43pr/rofi-glass-picker.rasi"')
fi
if ! index=$(rows | rofi -dmenu -no-custom -no-sort -format i -p '' \
    -theme-str "$picker_theme" "${picker_args[@]}"); then
    exit 0
fi
[[ "$index" =~ ^[0-9]+$ ]] && (( index < ${#wallpapers[@]} )) || exit 0

filter=$(printf '%s\n' Original Monochrome Noir Duotone "Color wash" Vibrant |
    rofi -dmenu -no-custom -p "Wallpaper filter" -theme-str 'mode-switcher { enabled: false; }') || exit 0
[[ "$filter" != "Color wash" ]] || filter=Wash
apply_wallpaper "${wallpapers[index]}" "${filter,,}"
