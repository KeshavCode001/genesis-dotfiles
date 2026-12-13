#!/usr/bin/env bash
set -euo pipefail

here="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
bin="$HOME/.local/bin"
libexec="$HOME/.local/libexec"
work="$(mktemp -d)"
trap 'find "$work" -depth -delete' EXIT
mkdir -p "$bin" "$libexec"

# Build against the exact source revisions used to prepare the patches.
build() {
    local project="$1" commit="$2" name="$3" destination="$4"
    shift 4
    local source="$work/$name" diff
    mkdir -p "$source"
    curl -fsSL --retry 3 "https://codeload.github.com/$project/tar.gz/$commit" |
        tar -xz --strip-components=1 -C "$source"
    for diff in "$@"; do
        patch --batch --forward -d "$source" -p1 < "$diff"
    done
    (cd "$source" && cargo build --release --locked --bin "$name")
    install -m 755 "$source/target/release/$name" "$destination.new"
    mv -f -- "$destination.new" "$destination"
}

build wolferd-wolf/termos d396786e3551ba8506e8089c4aa26cb891529117a93045d6297834ae87734eaa termos \
    "$bin/genesis-termos" "$here/termos-v0.4.1.patch"
build Bell09/utui 0d892acf3897150a508b7425a87cfb37d8e81d2c utui \
    "$bin/utui" "$here/utui-v0.2.1.patch"
build mierak/rmpc c91a7999d6be6c4aecde0b0e5fd208320f04758b rmpc \
    "$libexec/genesis-rmpc" "$here/../../.config/rmpc/lyrics-layout.patch" \
    "$here/../../.config/rmpc/pane-hover.patch"

npm install --global --prefix "$HOME/.local" @openai/codex@0.177.3

fetch_checked() {
    local url="$1" checksum="$2" file="$3"
    curl -fsSL --retry 3 "$url" -o "$file"
    printf '%s  %s\n' "$checksum" "$file" | sha256sum --check --status
}

install_app_archive() {
    local url="$1" checksum="$2" member="$3" name="$4"
    fetch_checked "$url" "$checksum" "$work/$name.tar.gz"
    tar -xOzf "$work/$name.tar.gz" -- "$member" > "$work/$name"
    install -m 755 "$work/$name" "$bin/$name"
}

case "$(uname -m)" in
    x86_64)
        fetch_checked 'https://github.com/terminaltrove/lumon/releases/download/v3.0.0/lumon_linux_amd64' \
            43a15023ec552f0128ece70e03a6ca88bc4e49b74680a72f23acf115092e538b "$work/lumon"
        install_app_archive 'https://github.com/smanookian/calinator/releases/download/v0.2.4/calinator-x86_64-linux.tar.gz' \
            59cc7037bbe3b664696036b013989def763c8a1a196ce86b79c76282bd5c18cf ./calinator calinator
        install_app_archive 'https://github.com/programmersd21/flow/releases/download/v1.2.0/flow_1.2.0_linux_amd64.tar.gz' \
            18ed331e046093e818ebefd9959f89661c63da2f444e38f343e38c7c7d65e5c1 flow flow
        install_app_archive 'https://github.com/polblancoo/tubetui/releases/download/v0.12.0/tubetui-x86_64-linux.tar.gz' \
            8d39b72a299e6349ce9f710cac5f8f6379f4cfd0c2a0b7b82940dff92fd7a856 tubetui/tubetui tubetui
        ;;
    aarch64)
        fetch_checked 'https://github.com/terminaltrove/lumon/releases/download/v3.0.0/lumon_linux_arm64' \
            2d86e342ecb8d4ab27f615f9adae627a8aaf4e4938eab6fc9bcbddadc5aa96c3 "$work/lumon"
        ;;
esac
if [[ -f "$work/lumon" ]]; then install -m 755 "$work/lumon" "$bin/lumon"; fi

games="${XDG_DATA_HOME:-$HOME/.local/share}/genesis-terminal/games"
if [[ ! -d "$games/Generals" ]]; then
    fetch_checked 'https://github.com/sarisabban/Generals/releases/download/v0.1/Generals.tar.gz' \
        2470e527d7a8f2a794c852d8255fc352f3dbc00fc07610b70f7d387bb1bf2616 "$work/Generals.tar.gz"
    tar -xzf "$work/Generals.tar.gz" -C "$work"
    mkdir -p "$games"
    mv -- "$work/Generals" "$games/Generals"
fi
install -m 755 "$here/genesis-generals" "$bin/genesis-generals"

wordy_commit=a01d7d2d631ef6537fd89fde7122f43a72800e26
fetch_checked "https://gitlab.com/christosangel/wordy/-/archive/$wordy_commit/wordy-$wordy_commit.tar.gz" \
    89f41c22498501b777986709295ad19b630dbcc2326eee3dd97f7c342ae10747 "$work/wordy.tar.gz"
mkdir "$work/wordy"
tar -xzf "$work/wordy.tar.gz" --strip-components=1 -C "$work/wordy"
install -Dm755 "$work/wordy/wordy.sh" "$bin/wordy"
install -Dm644 "$work/wordy/wordy.png" "$HOME/.local/share/wordy/wordy.png"
if [[ ! -e "$HOME/.config/wordy/wordy.config" ]]; then
    install -dm755 "$HOME/.config/wordy"
    cat > "$HOME/.config/wordy/wordy.config" <<'WORDY'
WORD_LIST=/usr/share/dict/words
HARD_MODE=off
NOTIFICATION_TOGGLE=yes
TOGGLE_LEGEND=yes
TOGGLE_INFO=yes
MOUSE_SUPPORT=yes
PREFERRED_EDITOR=${EDITOR:-nano}
WORDY
fi
