#!/usr/bin/env bash
set -euo pipefail

here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
themes=/usr/share/sddm/themes
name=43pr-astronaut
source_theme=$themes/sddm-astronaut-theme
stage=$(mktemp -d)
trap 'rm -rf -- "$stage"' EXIT

cp -a "$source_theme/." "$stage/"
patch --batch --forward -d "$stage" -p0 < "$here/astronaut.patch"
install -m 644 "$here/LoginTransition.qml" "$here/FieldGlass.qml" "$stage/Components/"
sed -i "s/^Name=.*/Name=$name/; s/^Theme-Id=.*/Theme-Id=$name/" "$stage/metadata.desktop"
config_file=$(sed -n 's/^ConfigFile=//p' "$stage/metadata.desktop")
[[ -n "$config_file" && -f "$stage/$config_file" ]]

if [[ ${1:-} == --preview ]]; then
    bash "$here/../.config/hypr/scripts/sddm-wallpaper.sh" "${XDG_CACHE_HOME:-$HOME/.cache}/43pr/rofi-wallpaper" "$stage"
    if [[ -r /var/lib/43pr-sddm/palette.conf ]]; then
        cp /var/lib/43pr-sddm/palette.conf "$stage/$config_file.user"
    fi
    sed -i 's|file:///var/lib/43pr-sddm/wallpaper.jpg|wallpaper.jpg|' "$stage/Main.qml"
    sddm-greeter-qt6 --test-mode --theme "$stage"
    exit
fi

if [[ $(id -u) == 0 ]]; then
    printf '%s\n' 'Run this script from your desktop account. It will request sudo for the system files.' >&2
    exit 1
fi

sudo -v
sudo install -d -m 0755 -o "$(id -u)" -g "$(id -g)" /var/lib/43pr-sddm
bash "$here/../.config/hypr/scripts/sddm-wallpaper.sh"
python3 - "$here/../.config/43pr/bin/theme.py" <<'PY'
import json
import runpy
import sys

theme = runpy.run_path(sys.argv[1])
active = theme["CACHE"] / "effective-palette.json"
if active.exists():
    theme["sync_sddm_palette"](json.loads(active.read_text()))
PY

font=$(fc-match -f '%{file}' Monocraft)
if [[ -n "$font" && "$(fc-match -f '%{family}' Monocraft)" == Monocraft* ]]; then
    sudo install -Dm644 "$font" "/usr/local/share/fonts/genesis/${font##*/}"
    sudo fc-cache -f /usr/local/share/fonts/genesis
fi
sudo install -d -m 0755 "$themes/$name"
sudo cp -r --no-preserve=ownership "$stage/." "$themes/$name/"
sudo ln -sfn /var/lib/43pr-sddm/palette.conf "$themes/$name/$config_file.user"
printf '[Theme]\nCurrent=%s\n' "$name" > "$stage/sddm.conf"
sudo install -m 0644 "$stage/sddm.conf" /etc/sddm.conf.d/zz-43pr-astronaut.conf
printf '%s\n' '43PR Astronaut will load the next time SDDM starts.'
