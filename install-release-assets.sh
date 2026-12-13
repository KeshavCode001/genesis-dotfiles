#!/usr/bin/env bash
set -euo pipefail

repo="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
version=v1.1.0
base="https://github.com/KeshavCode001/genesis-dotfiles/releases/download/$version"
cache=${XDG_CACHE_HOME:-"$HOME/.cache"}/genesis-assets/$version
wallpapers="$HOME/Pictures/Wallpapers"
mkdir -p "$cache" "$wallpapers" "$HOME/.cache"

install_pack() {
    local archive="$1" destination="$2" digest
    digest=$(awk -v name="$archive" '$2 == name {print $1}' "$repo/assets/release-SHA256SUMS")
    [[ "$digest" =~ ^[a-f0-9]{64}$ ]]
    if [[ ! -f "$cache/$archive" ]] ||
        ! (cd "$cache" && printf '%s  %s\n' "$digest" "$archive" | sha256sum -c --status); then
        printf 'Downloading %s\n' "$archive"
        curl -fL --retry 3 --continue-at - "$base/$archive" -o "$cache/$archive.part"
        (cd "$cache" && printf '%s  %s\n' "$digest" "$archive.part" | sha256sum -c) || {
            rm -f -- "$cache/$archive.part"
            return 1
        }
        mv -f -- "$cache/$archive.part" "$cache/$archive"
    fi
    # Existing wallpapers and locally customized Pocket artwork take precedence.
    tar --extract --gzip --file "$cache/$archive" --directory "$destination" \
        --skip-old-files --no-same-owner --no-same-permissions
}

install_pack genesis-wallpapers.tar.gz "$wallpapers"
install_pack genesis-pocket-art.tar.gz "$HOME/.cache"

template="$HOME/.local/share/shimejis/plantilla"
template_base="https://raw.githubusercontent.com/MisakoChan/shimeji-ee/46bf9e056d12ffd72e8c6e39b3399184b910769f/conf"
mkdir -p "$template"
for name in actions.xml behaviors.xml; do
    [[ -s "$template/$name" ]] && continue
    case "$name" in
        actions.xml) digest=8ab76eaa5c60f9a8050c2be9e6bec89beb0e5b9f4457924c4fe8eee4a96af6f9 ;;
        behaviors.xml) digest=eef640aeb6355cd9c067f3d9aba5358d5a1264739d5f04eb0af0541eeb56bf95 ;;
    esac
    curl -fsSL --retry 3 "$template_base/$name" -o "$cache/$name"
    (cd "$cache" && printf '%s  %s\n' "$digest" "$name" | sha256sum -c --status)
    install -m 644 "$cache/$name" "$template/$name"
done
