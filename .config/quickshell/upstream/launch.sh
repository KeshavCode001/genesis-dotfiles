#!/usr/bin/env bash
set -eu
base="${XDG_DATA_HOME:-$HOME/.local/share}/genesis-upstream"
source_dir="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/upstream"
asura="$base/asura/Asura-shell/Shell/quickshell"
serp="$base/serpantinum/src"
sync_qml() {
    if ! cmp -s "$source_dir/$1" "$2"; then
        cp "$source_dir/$1" "$2"
    fi
}

case "${1:-start}" in
    start|prepare)
        [[ -d "$asura" && -d "$serp/quickshell" ]] || exit 1
        python3 "$source_dir/prepare.py" "$asura" "$serp/quickshell"
        sync_qml GenesisKeycap.qml "$asura/GenesisKeycap.qml"
        sync_qml GenesisVinyl.qml "$asura/GenesisVinyl.qml"
        sync_qml GenesisKeycap.qml "$serp/quickshell/GenesisKeycap.qml"
        sync_qml GenesisDisplaySlider.qml "$asura/GenesisDisplaySlider.qml"
        sync_qml GenesisWallpaperButton.qml "$asura/GenesisWallpaperButton.qml"
        sync_qml GenesisWallhaven.qml "$asura/GenesisWallhaven.qml"
        sync_qml GenesisLyrics.qml "$asura/GenesisLyrics.qml"
        sync_qml AsuraMedia.qml.in "$asura/GenesisMedia.qml"
        sync_qml AsuraMenus.qml.in "$asura/GenesisMenus.qml"
        sync_qml SerpantinumEdges.qml.in "$serp/quickshell/GenesisEdges.qml"
        [[ "${1:-start}" != prepare ]] || exit 0
        QML_IMPORT_PATH="$base/imports" qs -n -d -p "$asura/GenesisMenus.qml"
        SERPANTINUM_DIR="$serp" QS_DIR="$serp/quickshell" LANG=en_US.UTF-8 \
            qs -n -d -p "$serp/quickshell/GenesisEdges.qml"
        ;;
    menu)
        shift
        exec qs -p "$asura/GenesisMenus.qml" ipc call barpopups "$@"
        ;;
    edge)
        shift
        exec qs -p "$serp/quickshell/GenesisEdges.qml" ipc call floating "$@"
        ;;
esac
