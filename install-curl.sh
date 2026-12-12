#!/usr/bin/env bash
set -euo pipefail

destination="$HOME/genesis-dotfiles"
upstream="https://github.com/KeshavCode001/genesis-dotfiles.git"
if ! command -v git >/dev/null; then
    sudo pacman -Syu --needed git
fi

if [[ -d "$destination/.git" ]]; then
    if [[ "$(git -C "$destination" remote get-url origin)" != "$upstream" ]]; then
        printf 'The existing checkout at %s has a different origin.\n' "$destination" >&2
        exit 1
    fi
    git -C "$destination" pull --ff-only
else
    git clone --depth 1 "$upstream" "$destination"
fi

exec bash "$destination/install.sh" "$@" </dev/tty
