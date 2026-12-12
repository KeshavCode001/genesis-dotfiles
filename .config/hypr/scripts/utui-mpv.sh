#!/usr/bin/env bash
set -eu

# Use system mpv directly once the installed packages agree on their ABI.
if ! /usr/bin/mpv --no-config --version >/dev/null 2>&1; then
    compat="${XDG_DATA_HOME:-$HOME/.local/share}/genesis-utui/mpv/usr/lib"
    export LD_LIBRARY_PATH="$compat${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

export PATH="$HOME/.local/bin:$PATH"
exec /usr/bin/mpv "$@"
