#!/usr/bin/env bash
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
config="$HOME/.config"
data="${XDG_DATA_HOME:-$HOME/.local/share}"
state="${XDG_STATE_HOME:-$HOME/.local/state}"
wallpapers="$HOME/Pictures/Wallpapers"
config_only=false
packages_only=false
case "${1:-}" in
    "") ;;
    --config-only) config_only=true ;;
    --packages-only) packages_only=true ;;
    -h|--help) printf 'Usage: bash install.sh [--config-only | --packages-only]\n'; exit 0 ;;
    *) printf 'Unknown option: %s\n' "$1" >&2; exit 2 ;;
esac

if (( EUID == 0 )); then
    printf 'Run the installer as your desktop user.\n' >&2
    exit 1
fi

install_packages() {
    if ! command -v pacman >/dev/null || ! command -v sudo >/dev/null; then
        printf 'Genesis requires an Arch-based system with pacman and sudo.\n' >&2
        exit 1
    fi
    sudo pacman -Syu --needed git rsync curl
    local pkg aur_helper work
    local -a official=() aur=()
    while IFS= read -r pkg; do
        if pacman -Si "$pkg" >/dev/null 2>&1; then
            official+=("$pkg")
        elif ! pacman -Q "$pkg" >/dev/null 2>&1; then
            aur+=("$pkg")
        fi
    done < <(awk '{sub(/#.*/, ""); if (NF) print $1}' "$repo/packages.txt" | sort -u)
    if (( ${#official[@]} )); then
        sudo pacman -S --needed "${official[@]}"
    fi
    (( ${#aur[@]} )) || return 0
    if command -v paru >/dev/null; then
        aur_helper=paru
    elif command -v yay >/dev/null; then
        aur_helper=yay
    else
        sudo pacman -S --needed base-devel
        work="$(mktemp -d)"
        git clone --depth 1 https://aur.archlinux.org/yay.git "$work/yay"
        (cd "$work/yay" && makepkg -si)
        rm -rf -- "$work"
        aur_helper=yay
    fi
    "$aur_helper" -S --needed "${aur[@]}"
}

install_upstream() {
    local base="$data/genesis-upstream" name="$1" source="$2" commit="$3" work
    [[ -d "$base/$name" ]] && return 0
    mkdir -p -- "$base"
    work="$(mktemp -d "$base/.upstream.XXXXXX")"
    if curl --fail --silent --show-error --location --retry 2 \
        "https://codeload.github.com/$source/tar.gz/$commit" -o "$work/source.tar.gz" &&
        mkdir "$work/tree" &&
        tar -xzf "$work/source.tar.gz" --strip-components=1 -C "$work/tree" &&
        mv -T -- "$work/tree" "$base/$name"; then
        rm -rf -- "$work"
    else
        rm -rf -- "$work"
        return 1
    fi
}

if ! "$config_only"; then
    install_packages
    bash "$repo/extras/terminal/install.sh"
    if "$packages_only"; then exit 0; fi
    install_upstream asura rlucas25/ASURA-linux 560d068cbe2f3bcf2923c07c2f1bdc853db9bd3b
    install_upstream serpantinum ilyamiro/serpantinum 2e7ecfe1233fd54c489595539769739641f93be3
    mkdir -p -- "$data/genesis-upstream/imports"
    ln -sfnT -- ../asura/Asura-shell/Shell/quickshell "$data/genesis-upstream/imports/qs"
fi

backup="$(mktemp -d "$HOME/.genesis-backup.XXXXXX")"
sync_tree() {
    mkdir -p -- "$2"
    rsync -a --checksum --backup --backup-dir="$backup/$3" -- "$1/" "$2/"
}

sync_tree "$repo/.config" "$config" config
if [[ -e "$HOME/.zshrc" || -L "$HOME/.zshrc" ]]; then
    mkdir -p "$backup/home"
    cp -a -- "$HOME/.zshrc" "$backup/home/"
fi
ln -sfnT -- .config/.zshrc "$HOME/.zshrc"
mkdir -p "$HOME/.local/bin"
if [[ -e "$HOME/.local/bin/rmpc" || -L "$HOME/.local/bin/rmpc" ]]; then
    mkdir -p "$backup/bin"
    cp -a -- "$HOME/.local/bin/rmpc" "$backup/bin/"
fi
ln -sfnT -- "$config/rmpc/launch" "$HOME/.local/bin/rmpc"
ln -sfnT -- "$data/genesis-terminal/termos-open" "$HOME/.local/bin/termos-open"
sync_tree "$repo/assets/icons" "$data/icons" icons
sync_tree "$repo/assets/fonts" "$data/fonts" fonts
sync_tree "$repo/extras/pocket-dots/bin" "$HOME/.local/bin" helpers
sync_tree "$repo/extras/pokemon/bin" "$HOME/.local/bin" pokemon
sync_tree "$repo/extras/vscode" "$HOME/.vscode/extensions" vscode
sync_tree "$repo/extras/obsidian" "$HOME/Documents/Genesis Hub" obsidian
mkdir -p -- "$wallpapers" "$state/mpd/playlists" "$HOME/Music"
sync_tree "$repo/assets/terminal-wallpapers" "$config/hypr/wallpapers-terminal" terminal-wallpapers
cp --update=none -- "$repo/assets/genesis-wallpaper.jpg" "$wallpapers/Genesis.jpg"

if ! "$config_only"; then
    bash "$repo/install-release-assets.sh"
    "$HOME/.local/bin/poke-fetch-all" --metadata-only ||
        printf 'Some optional Pokédex data could not be fetched. Retry with ~/.local/bin/poke-fetch-all --metadata-only.\n' >&2
    fc-cache -f "$data/fonts"
    if command -v code >/dev/null && ! code --list-extensions | grep -Fixq PKief.material-icon-theme; then
        code --install-extension PKief.material-icon-theme || printf 'The VS Code icon extension could not be installed.\n' >&2
    fi
    XDG_DATA_HOME="$data" bash "$config/quickshell/upstream/launch.sh" prepare
    if ! bash "$config/rofi/build-attached.sh"; then
        printf 'Using packaged Rofi because the optional attached-animation build failed.\n' >&2
    fi
    if [[ ! -s "$state/43pr/state.json" ]]; then
        python3 "$config/43pr/bin/theme.py" wallpaper "$wallpapers/Genesis.jpg"
    else
        python3 "$config/43pr/bin/theme.py" apply
    fi
    if systemctl --user daemon-reload; then
        systemctl --user enable --now mpd.service mpd-mpris.service || \
            printf 'MPD could not start. See systemctl --user status mpd.service.\n' >&2
        systemctl --user enable wl_shimeji.socket ||
            printf 'The optional Pokémon desktop mascot service could not be enabled.\n' >&2
        systemctl --user enable --now genesis-vivaldi-palette.service || \
            printf 'Vivaldi could not start its palette service. See systemctl --user status genesis-vivaldi-palette.service.\n' >&2
    fi
    printf 'To activate website theming in Vivaldi, load the unpacked extension from %s.\n' "$config/vivaldi-matugen/web-extension"
fi

printf 'Genesis installed. Replaced files are backed up in %s\n' "$backup"
printf 'Log out and back into Hyprland to load the desktop.\n'
