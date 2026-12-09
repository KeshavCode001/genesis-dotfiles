test -r /usr/share/cachyos-fish-config/cachyos-config.fish; and source /usr/share/cachyos-fish-config/cachyos-config.fish

# Completely override the CachyOS fastfetch greeting function
function fish_greeting
end

starship init fish | source

if status is-interactive
    type -q pokemon-colorscripts; and pokemon-colorscripts -r
end

# Auto-start Hyprland on a direct TTY1 login
if type -q start-hyprland; and status is-login; and test "$XDG_SESSION_TYPE" = tty; and test "$XDG_VTNR" = 1; and test -z "$DISPLAY"; and test -z "$WAYLAND_DISPLAY"
    exec start-hyprland
end
set -gx BROWSER vivaldi-stable

fish_add_path $HOME/.spicetify

# opencode

# Hermes Agent command
fish_add_path "$HOME/.local/bin"
