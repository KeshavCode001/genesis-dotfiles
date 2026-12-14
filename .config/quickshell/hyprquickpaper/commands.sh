#!/usr/bin/env bash
# Usage: commands.sh <wallpaper-file> [transition] [duration-seconds]
# transition: any awww transition name (default: outer)
# Both optional arguments are passed in by the wallpaper picker's settings menu.

img="$1"
transition="${2:-outer}"
duration="${3:-0.6}"

case "$transition" in
    none|simple|fade|left|right|top|bottom|wipe|wave|grow|outer|center|any|random) ;;
    *) transition=outer ;;
esac
[[ "$duration" =~ ^[0-9]+([.][0-9]+)?$ ]] || duration=0.6

fps=$(hyprctl -j monitors | jq '[.[].refreshRate] | max // 60 | round')
[[ "$fps" =~ ^[0-9]+$ ]] || fps=60
transition_args=(--transition-type "$transition" --transition-duration "$duration"
                 --transition-fps "$fps" --transition-bezier 0.22,0.61,0.36,1)
# Use small color steps so a wipe or wave fades its advancing edge.
transition_args+=(--transition-step 4)

mkdir -p "$HOME/.cache/43pr"
# Keep concurrent selection requests from interleaving the wallpaper and its palette.
exec 9>"$HOME/.cache/43pr/wallpaper-change.lock"
flock -w 30 9 || exit 1

cache="$HOME/.cache/43pr"
view="$cache/wallpaper-view.json"
mode=${4:-}
filter=${5:-original}
zoom=100
loop_start=${6:-0}
loop_end=${7:-0}
loop_hold=${8:-0}
loop_tail=${9:-5}
sharpness=${11:-standard}
case "$mode" in
    zoom)
        IFS= read -r img < "$cache/last-wallpaper" || exit 0
        filter=$(jq -r '.filter // "original"' "$view" 2>/dev/null) || filter=original
        zoom=$(jq -r '.zoom // 100' "$view" 2>/dev/null) || zoom=100
        previous=$zoom
        zoom=$((zoom + $5))
        (( zoom < 50 )) && zoom=50
        (( zoom > 200 )) && zoom=200
        [[ "$zoom" != "$previous" ]] || exit 0
        ;;
    restore)
        filter=$(jq -r '.filter // "original"' "$view" 2>/dev/null) || filter=original
        zoom=$(jq -r '.zoom // 100' "$view" 2>/dev/null) || zoom=100
        ;;
esac

if [[ "$mode" == restore || "$mode" == zoom ]]; then
    sharpness=$(jq -r '.sharpness // "standard"' "$view" 2>/dev/null) || sharpness=standard
    loop_start=$(jq -r '.start // 0' "$view" 2>/dev/null) || loop_start=0
    loop_end=$(jq -r '.end // 0' "$view" 2>/dev/null) || loop_end=0
    loop_tail=$(jq -r '.tail // 5' "$view" 2>/dev/null) || loop_tail=5
    loop_hold=$(jq -r 'if .loopConfigured then .hold // 0 else 0 end' "$view" 2>/dev/null) || loop_hold=0
fi
for seconds in "$loop_start" "$loop_end" "$loop_hold" "$loop_tail"; do
    [[ "$seconds" =~ ^[0-9]{1,6}$ ]] || exit 2
done
case "$sharpness" in standard|extra) ;; *) exit 2 ;; esac

[[ -f "$img" ]] || exit 1
img=$(realpath -- "$img") || exit 1
image_filter=()
shader=""
case "$filter" in
    original) ;;
    monochrome) image_filter=(-colorspace Gray -colorspace sRGB); shader='vec3(luma)' ;;
    noir) image_filter=(-colorspace Gray -colorspace sRGB -level '13%,87%'); shader='vec3(clamp((luma-0.13)/0.74,0.0,1.0))' ;;
    duotone) image_filter=(-colorspace Gray -colorspace sRGB +level-colors '#1c0d3d,#ffae8c'); shader='mix(vec3(0.11,0.05,0.24),vec3(1.0,0.68,0.55),luma)' ;;
    wash) image_filter=(-fill '#8aaac8' -colorize 22); shader='mix(rgb,vec3(0.54,0.67,0.78),0.22)' ;;
    vibrant) image_filter=(-modulate 100,140,100); shader='clamp(mix(vec3(luma),rgb,1.4),0.0,1.0)' ;;
    *) exit 2 ;;
esac

save_view() {
    local temp
    temp=$(mktemp "$cache/.wallpaper-view.XXXXXX") || return 1
    jq -n --arg filter "$filter" --argjson zoom "$zoom" --arg start "$loop_start" --arg end "$loop_end" --arg hold "$loop_hold" --arg tail "$loop_tail" --arg sharpness "$sharpness" \
        '{filter:$filter, zoom:$zoom, start:$start, end:$end, hold:$hold, tail:$tail, loopConfigured:true, sharpness:$sharpness}' > "$temp" &&
        mv -f -- "$temp" "$view"
}

frames="$cache/gif-frames"
theme_img="$img"
video=false
case "${img,,}" in
    *.gif|*.mp4|*.mkv|*.webm|*.mov) video=true ;;
esac

fail() {
    echo "Wallpaper: $1" >&2
    notify-send "Wallpaper picker" "$1"
    exit 1
}

player=(mpvpaper)
decoder=(ffmpeg)
if "$video" && ! mpvpaper --help >/dev/null 2>&1; then
    runtime="${XDG_DATA_HOME:-$HOME/.local/share}/genesis-wallpaper-runtime/usr"
    player=(env "LD_LIBRARY_PATH=$runtime/lib" mpvpaper)
    decoder=(env "LD_LIBRARY_PATH=$runtime/lib" "$runtime/bin/ffmpeg")
fi

if "$video" || [[ "${img,,}" == *.gif ]]; then
    mkdir -p "$frames"
    key=$(stat --printf '%n:%i:%s:%y' -- "$img" | sha256sum)
    theme_img="$frames/${key%% *}.png"
    if [[ ! -s "$theme_img" ]]; then
        frame=$(mktemp --suffix=.png "$frames/.frame.XXXXXX") || exit 1
        if [[ "${img,,}" != *.gif ]]; then
            "${decoder[@]}" -nostdin -loglevel error -y -i "$img" -frames:v 1 -update 1 "$frame" \
                2>>"$cache/theme.log"
        else
            magick "${img}[0]" "$frame" 2>>"$cache/theme.log"
        fi
        if [[ ! -s "$frame" ]]; then
            rm -f -- "$frame"
            fail "Could not decode ${img##*/}."
        fi
        mv -f -- "$frame" "$theme_img" || exit 1
    fi
fi

margin_color="#202020"
if "$video" || (( zoom < 100 )); then
    mkdir -p "$frames"
    color_key=$(stat --printf '%n:%i:%s:%y' -- "$theme_img" | sha256sum)
    color_file="$frames/${color_key%% *}-$filter-edge-color"
    if [[ -s "$color_file" ]]; then
        read -r margin_color < "$color_file"
    else
        # The perimeter estimates the background better than averaging the subject.
        sample=$(magick "$theme_img" -auto-orient "${image_filter[@]}" -resize '48x48!' \
            \( +clone -crop 48x1+0+0 +repage \) \( -clone 0 -crop 48x1+0+47 +repage \) \
            \( -clone 0 -rotate 90 -crop 48x1+0+0 +repage \) \( -clone 0 -rotate 90 -crop 48x1+0+47 +repage \) \
            -delete 0 -append -scale 1x1! -alpha off -depth 8 -format '#%[hex:p{0,0}]' info:)
        if [[ "$sample" =~ ^#[[:xdigit:]]{6}$ ]]; then
            margin_color=$sample
            printf '%s\n' "$margin_color" > "$color_file"
        fi
    fi
fi

if "$video"; then
    video_zoom=$(awk -v zoom="$zoom" 'BEGIN {printf "%.6f", log(zoom/100)/log(2)}')
    panscan=1
    (( zoom >= 100 )) || panscan=0
    socket="$cache/wallpaper-player.sock"
    if [[ "$mode" == zoom && -S "$socket" ]] && python3 - "$socket" "$video_zoom" "$panscan" "$margin_color" <<'PYTHON'
import json
import socket
import sys

try:
    with socket.socket(socket.AF_UNIX) as client:
        client.settimeout(0.4)
        client.connect(sys.argv[1])
        with client.makefile() as replies:
            for key, value in (("background-color", sys.argv[4]), ("panscan", float(sys.argv[3])), ("video-zoom", float(sys.argv[2]))):
                command = {"command": ["set_property", key, value], "request_id": 1}
                client.sendall((json.dumps(command) + "\n").encode())
                for line in replies:
                    reply = json.loads(line)
                    if reply.get("request_id") == 1:
                        if reply["error"] != "success":
                            sys.exit(1)
                        break
                else:
                    sys.exit(1)
        sys.exit(0)
except (OSError, ValueError):
    pass
sys.exit(1)
PYTHON
    then
        save_view
        exit $?
    fi
fi

if ! "$video" || [[ "$filter" != original || "$zoom" != 100 ]]; then
    mkdir -p "$frames"
    key=$(stat --printf '%n:%i:%s:%y' -- "$theme_img" | sha256sum)
    target=""
    if ! "$video"; then
        target=$(hyprctl -j monitors | jq -r 'if length > 0 then
            "\(map(.width) | max)x\(map(.height) | max)" else empty end')
    fi
    rendered="$frames/${key%% *}-$filter-$zoom-${target:-native}-$sharpness-v5.png"
    if [[ ! -s "$rendered" ]]; then
        crop=()
        if (( zoom > 100 )); then
            percent=$(awk -v zoom="$zoom" 'BEGIN {printf "%.4f", 10000/zoom}')
            crop=(-gravity center -crop "${percent}%x${percent}%" +repage)
        fi
        frame=$(mktemp --suffix=.png "$frames/.look.XXXXXX") || exit 1
        sharpen=()
        if ! "$video"; then
            if [[ -n "$target" ]]; then
                if (( zoom < 100 )); then
                    width=${target%x*}
                    height=${target#*x}
                    sharpen=(-filter Lanczos -resize "$((width * zoom / 100))x$((height * zoom / 100))")
                else
                    sharpen=(-filter Lanczos -resize "${target}^")
                fi
            fi
            if [[ "$sharpness" == extra ]]; then
                sharpen+=(-unsharp 0x1+1.25+0.02)
            else
                sharpen+=(-unsharp 0x0.8+0.65+0.02)
            fi
            if [[ -n "$target" ]] && (( zoom < 100 )); then
                sharpen+=(-background "$margin_color" -gravity center -extent "$target")
            fi
        fi
        if ! magick "$theme_img" -auto-orient "${crop[@]}" "${image_filter[@]}" "${sharpen[@]}" "$frame"; then
            rm -f -- "$frame"
            fail "Could not render wallpaper effects."
        fi
        mv -f -- "$frame" "$rendered" || exit 1
    fi
    theme_img=$rendered
fi


playback_file=$img
blend_options=""
if "$video" && (( loop_hold > 0 && loop_start == 0 && loop_end == 0 )); then
    blend_key=$(stat --printf '%n:%i:%s:%y' -- "$img" | sha256sum)
    blend="$frames/${blend_key%% *}-tail-$loop_tail-blend-v1.mp4"
    blend_times="$blend.times"
    if [[ ! -s "$blend" || ! -s "$blend_times" ]]; then
        blend_tool="$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")/loop-blend.py"
        notify-send "Live wallpaper" "Preparing a smooth ending loop…"
        if timing=$(nice -n 10 python3 "$blend_tool" "$img" "$blend" "$loop_tail" "${decoder[@]}" 2>>"$cache/mpvpaper.log"); then
            printf '%s\n' "$timing" > "$blend_times"
        fi
    fi
    if [[ -s "$blend" && -s "$blend_times" ]]; then
        read -r blend_start blend_end < "$blend_times"
        playback_file=$blend
        blend_options=",genesis_loop-blend_start=$blend_start,genesis_loop-blend_end=$blend_end"
    fi
fi

if "$video"; then
    "${player[@]}" --help >/dev/null 2>&1 || fail "mpvpaper could not start."
    awww img "$theme_img" "${transition_args[@]}" || fail "Could not display the video preview."
else
    awww img "$theme_img" "${transition_args[@]}" || fail "Could not display ${img##*/}."
fi

pkill -CONT -x mpvpaper
pkill -x mpvpaper
if "$video"; then
    [[ "$transition" == none || "$transition" == simple ]] || sleep "$duration"
    rm -f -- "$socket"
    options="no-config no-audio hwdec=auto scale=bicubic cscale=bilinear dscale=mitchell panscan=$panscan video-zoom=$video_zoom input-ipc-server=$socket"
    options+=" background-color=$margin_color"
    [[ "$sharpness" != extra ]] || options+=" sharpen=0.35"
    loop_script="$(dirname -- "$(realpath -- "${BASH_SOURCE[0]}")")/live-loop.lua"
    if [[ "$loop_hold" == 0 && "$loop_start" == 0 && "$loop_end" == 0 ]]; then
        options+=" loop-file=inf"
    else
        options+=" loop-file=inf keep-open=yes start=$loop_start scripts=$loop_script script-opts=genesis_loop-start=$loop_start,genesis_loop-finish=$loop_end,genesis_loop-hold=$loop_hold,genesis_loop-tail=$loop_tail$blend_options"
    fi
    if [[ "$loop_hold" != 0 ]]; then
        # Keep compressed packets around the backward seek in memory.
        options+=" cache=yes cache-pause=no cache-secs=2 demuxer-max-bytes=24MiB demuxer-max-back-bytes=64MiB"
    fi
    options+=" terminal=no msg-level=all=warn"
    if [[ -n "$shader" ]]; then
        shader_file="$frames/$filter.glsl"
        cat > "$shader_file" <<GLSL
//!HOOK MAIN
//!BIND HOOKED
vec4 hook() {
    vec4 pixel = HOOKED_tex(HOOKED_pos);
    vec3 rgb = pixel.rgb;
    float luma = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
    return vec4($shader, pixel.a);
}
GLSL
        options+=" glsl-shader=$shader_file"
    fi
    setsid "${player[@]}" -p -a full -o "$options" '*' "$playback_file" \
        9>&- >>"$cache/mpvpaper.log" 2>&1 &
    player_pid=$!
    sleep 0.8
    kill -0 "$player_pid" 2>/dev/null || fail "Could not play ${img##*/}."
    printf '%s\n' "$img" > "$cache/last-live"
else
    rm -f "$cache/last-live"
fi

[[ "$mode" == restore ]] || save_view || exit 1
if [[ "$mode" == restore || "$mode" == zoom ]]; then
    bash "$HOME/.config/hypr/scripts/sddm-wallpaper.sh" "$theme_img" 2>>"$cache/theme.log"
    exit 0
fi

[[ -n "$theme_img" && -f "$theme_img" ]] || exit 0
printf '%s\n' "$img" > "$HOME/.cache/43pr/last-wallpaper"
ln -sfn -- "$(realpath -- "$theme_img")" "$HOME/.cache/43pr/rofi-wallpaper"
bash "$HOME/.config/hypr/scripts/rofi-glass-preview.sh" 9>&- 2>>"$HOME/.cache/43pr/theme.log" &
preview_pid=$!
if [[ "$mode" != "notheme" ]]; then
    python3 "$HOME/.config/43pr/bin/theme.py" wallpaper "$theme_img" \
        >>"$HOME/.cache/43pr/theme.log" 2>&1
fi
bash "$HOME/.config/hypr/scripts/sddm-wallpaper.sh" "$theme_img" 2>>"$HOME/.cache/43pr/theme.log"
wait "$preview_pid"
