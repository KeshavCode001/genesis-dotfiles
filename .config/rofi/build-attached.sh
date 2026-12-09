#!/usr/bin/env bash
# Build the Genesis launcher variant locally, leaving the system Rofi installed.
set -euo pipefail
here=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
stage=$(mktemp -d)
trap 'find "$stage" -depth -delete' EXIT

fetch_source() {
    curl --fail --silent --show-error --location --retry 2 \
        "https://codeload.github.com/$1/tar.gz/$2" |
        tar -xz --strip-components=1 -C "$3"
}

fetch_source davatorium/rofi refs/tags/2.1.1 "$stage"
fetch_source sardemff7/libgwater d86f9903efb9c490c0e3b0316d7f2da5b5a5632c "$stage/subprojects/libgwater"
fetch_source sardemff7/libnkutils d436ee7a35eae0a6f926f375727bb3f99bc285f4 "$stage/subprojects/libnkutils"
patch --directory "$stage" -p1 < "$here/attached-slide.patch"
meson setup "$stage/build" "$stage" --buildtype=release
ninja -C "$stage/build" rofi
destination="$HOME/.local/libexec/genesis"
install -d "$destination"
install -m 755 "$stage/build/rofi" "$destination/rofi.new"
mv -f "$destination/rofi.new" "$destination/rofi"
