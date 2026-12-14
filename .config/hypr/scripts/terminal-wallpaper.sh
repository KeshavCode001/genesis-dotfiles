#!/usr/bin/env bash
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
state="${XDG_STATE_HOME:-$HOME/.local/state}/43pr"
selection="$state/terminal-wallpaper"
active="$state/terminal-wallpaper-active"
library="$config/hypr/wallpapers-terminal"

is_terminal() {
    jq -e '.themeType == "terminal"' "$config/quickshell/state/hub.json" >/dev/null 2>&1
}

apply_wallpaper() {
    local selected=${1:-} image transition=none duration=0.6 fps=60
    local settings="$config/quickshell/hyprquickpaper/settings.json"
    if [[ ${2:-} == pick ]]; then
        transition=$(jq -r '.transition // "fade"' "$settings" 2>/dev/null) || transition=fade
        duration=$(jq -r '.transitionDuration // 0.6' "$settings" 2>/dev/null) || duration=0.6
        case "$transition" in
            none|simple|fade|left|right|top|bottom|wipe|wave|grow|outer|center|any|random) ;;
            *) transition=fade ;;
        esac
        [[ "$duration" =~ ^[0-9]+([.][0-9]+)?$ ]] || duration=0.6
        fps=$(hyprctl -j monitors 2>/dev/null | jq '[.[].refreshRate] | max // 60 | round') || fps=60
        [[ "$fps" =~ ^[1-9][0-9]*$ ]] || fps=60
    fi
    [[ -n "$selected" && "$selected" != */* ]] || selected=Halftone.png
    image="$library/$selected"
    # Preserve selections saved before the picker started saving extensions.
    [[ -r "$image" ]] || image="$library/$selected.png"
    [[ -r "$image" ]] || image="$library/Halftone.png"
    [[ -f "$image" && -r "$image" ]] || return 1
    awww img "$image" --transition-type "$transition" --transition-duration "$duration" \
        --transition-fps "$fps" --transition-bezier 0.22,0.61,0.36,1 --transition-step 4 || return 1
    pkill -CONT -x mpvpaper || true
    pkill -x mpvpaper || true
    printf '%s\n' "${image##*/}" > "$selection"
    touch "$active"
    if ! bash "$config/hypr/scripts/sddm-wallpaper.sh" "$image"; then
        printf 'Could not sync lock and login wallpaper: %s\n' "$image" >&2
    fi
}

favorites="$state/terminal-wallpaper-favorites"
local_library="$HOME/Pictures/Wallpapers"

import_monochrome() {
    local source=$1 name target temporary
    name=${source##*/}
    # Keep the source extension in the name so similarly named files stay distinct.
    target="$library/${name%.*} (${name##*.}, Mono).jpg"
    if [[ ! -f "$target" ]]; then
        temporary=$(mktemp "$library/.mono.XXXXXX") || return 1
        if ! magick "$source" -auto-orient -background '#080808' -alpha remove -alpha off \
                -resize '4096x4096>' -colorspace Gray -strip -quality 96 "jpg:$temporary"; then
            rm -f -- "$temporary"
            return 1
        fi
        chmod 644 "$temporary"
        mv -f -- "$temporary" "$target"
    fi
    printf '%s\n' "$target"
}

restore_preview() {
    if [[ -n "${original:-}" ]] && is_terminal &&
        [[ "$(cat "$selection" 2>/dev/null || true)" == "$saved_selection" ]]; then
        awww img "$original" --transition-type none || true
    fi
}

case "${1:-}" in
    check) is_terminal; exit ;;
    import)
        [[ $# == 2 && -f "$2" ]] || exit 2
        import_monochrome "$2"
        exit ;;
    select)
        is_terminal || exit 1
        [[ $# == 2 && "$2" == /* && -f "$2" && -r "$2" && ! "$2" =~ [[:cntrl:]] ]] || exit 2
        case "${2,,}" in
            *.png|*.jpg|*.jpeg|*.webp) ;;
            *) exit 2 ;;
        esac
        mkdir -p "$library"
        image=$2
        if [[ ! "${image%/*}" -ef "$library" ]]; then
            image=$(import_monochrome "$image") || { notify-send 'Wallpaper import failed'; exit 1; }
        fi
        picked=${image##*/}
        set -- pick
        ;;
    pick) exec bash "$config/quickshell/upstream/launch.sh" menu wallpapers ;;
    rofi)
        is_terminal || exit 0
        mkdir -p "$state"
        set -- pick
        trap restore_preview EXIT
        source_dir=$library
        shortlist=false
        picker_alpha=$(jq -r '.themeOverrides.terminal.opacity // 0.97 | ([0.2, ., 1] | sort | .[1]) * 255 | round' "$config/quickshell/state/hub.json")
        printf -v picker_bg '#080808%02x' "$picker_alpha"
        while :; do
            images=()
            while IFS= read -r -d '' image; do
                [[ "$image" =~ [[:cntrl:]] ]] && continue
                if $shortlist && ! rg -Fxq -- "${image##*/}" "$favorites" 2>/dev/null; then
                    continue
                fi
                images+=("$image")
            done < <(find -H "$source_dir" -maxdepth 1 -type f \
                \( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \) \
                -print0 2>/dev/null | sort -z)

            prompt="Terminal wallpapers"
            [[ "$source_dir" != "$local_library" ]] || prompt="Import as monochrome"
            ! $shortlist || prompt="Favorite wallpapers"
            status=0
            index=$(
                {
                    if (( ${#images[@]} == 0 )); then
                        printf 'No wallpapers in this view\n'
                    fi
                    for image in "${images[@]}"; do
                        name=${image##*/}
                        prefix=""
                        if rg -Fxq -- "$name" "$favorites" 2>/dev/null; then prefix='★ '; fi
                        printf '%s\0icon\x1f%s\n' "$prefix${name%.*}" "$image"
                    done
                } | rofi -dmenu -p "$prompt" -theme "$config/rofi/terminal.rasi" -no-custom -no-global-kb -format i \
                    -mesg 'F5 Preview   F6 Favorite   F7 Favorites view   F8 Local / Terminal' \
                    -kb-custom-1 F5 -kb-custom-2 F6 -kb-custom-3 F7 -kb-custom-4 F8 \
                    -theme-str "window { background-color: $picker_bg; }" \
                    -theme-str 'configuration { show-icons: true; } element { children: [ element-icon, element-text ]; spacing: 12px; } element-icon { size: 42px; } listview { lines: 7; }'
            ) || status=$?
            case "$status" in
                12) source_dir=$library
                    if $shortlist; then shortlist=false; else shortlist=true; fi
                    continue ;;
                13) shortlist=false
                    if [[ "$source_dir" == "$library" ]]; then source_dir=$local_library; else source_dir=$library; fi
                    continue ;;
                0|10|11) ;;
                *) exit 0 ;;
            esac
            [[ "$index" =~ ^[0-9]+$ ]] && (( index < ${#images[@]} )) || continue
            image=${images[index]}
            if [[ "$source_dir" == "$local_library" ]]; then
                if ! image=$(import_monochrome "$image"); then
                    notify-send 'Wallpaper import failed'
                    continue
                fi
            fi
            picked=${image##*/}
            case "$status" in
                10)
                    if [[ -z "${original:-}" ]]; then
                        saved_selection=$(cat "$selection" 2>/dev/null || true)
                        original="$library/${saved_selection:-Halftone.png}"
                        [[ -f "$original" ]] || original="$library/Halftone.png"
                    fi
                    awww img "$image" --transition-type none || notify-send 'Wallpaper preview failed'
                    ;;
                11)
                    temporary=$(mktemp "$state/.wallpaper-favorites.XXXXXX")
                    if rg -Fxq -- "$picked" "$favorites" 2>/dev/null; then
                        rg -Fvx -- "$picked" "$favorites" > "$temporary" || true
                    else
                        [[ ! -f "$favorites" ]] || cat "$favorites" > "$temporary"
                        printf '%s\n' "$picked" >> "$temporary"
                    fi
                    mv -- "$temporary" "$favorites"
                    ;;
                0)
                    # Start the configured transition from the committed wallpaper.
                    restore_preview
                    original=""
                    break ;;
            esac
        done
        ;;
    sync|restore) picked="" ;;
    *) exit 2 ;;
esac

mkdir -p "$state"
exec 9>"$state/terminal-wallpaper.lock"
flock 9
if is_terminal; then
    [[ "$1" != sync || ! -e "$active" ]] || exit 0
    if [[ -z "$picked" ]]; then
        picked=Halftone
        [[ ! -r "$selection" ]] || IFS= read -r picked < "$selection" || picked=Halftone
    fi
    apply_wallpaper "$picked" "$1"
    if [[ "$1" == pick ]]; then
        exec 9>&-
        exec python3 "$config/43pr/bin/theme.py" apply
    fi
elif [[ "$1" == sync && -e "$active" ]]; then
    bash "$config/hypr/scripts/wallpaper-restore.sh" 9>&-
    rm -f "$active"
else
    exit 1
fi
