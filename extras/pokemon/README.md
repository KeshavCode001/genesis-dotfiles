# Optional desktop Pokémon

The desktop mascot runs independently of Waybar and the Pocket Dots notch. It uses the Pocket Dots team tools and the wl_shimeji Wayland overlay.

The full Genesis installer installs the Wayland overlay, Pocket Dots helpers, base artwork, and the [Shimeji-ee template](https://github.com/MisakoChan/shimeji-ee/tree/46bf9e056d12ffd72e8c6e39b3399184b910769f/conf). It enables the overlay socket for the next login.

Run `poke-team add 133` to add Eevee and `poke-team pasear on` to enable walking. From Hyprland, run `systemctl --user daemon-reload`, then `systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE` and `systemctl --user start 43pr-pokemon.path 43pr-pokemon.timer`.

The same units start from the Hyprland configuration on login. Use `poke-team pasear off` to disable walking. The local team save and sprite cache are generated per user. GitHub-based progression is disabled in the notch.
