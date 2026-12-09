# Genesis Dotfiles

An Arch-based Hyprland desktop built on [43PR](https://github.com/43PR/dotfiles), with wallpaper-based Matugen colors, two bars, Quickshell widgets, Rofi, GTK theming, and a terminal music player.

## Install

On an Arch-based system with Git, sudo, internet access, and a Hyprland build that supports Lua configuration, run this as your desktop user.

```bash
git clone --depth 1 https://github.com/KeshavCode001/genesis-dotfiles.git ~/genesis-dotfiles && bash ~/genesis-dotfiles/install.sh
```

The installer upgrades Arch packages and installs the dependencies in [packages.txt](packages.txt) through pacman and an AUR helper. It copies configs into place and saves replaced files under `~/.genesis-backup.*`. Run `bash install.sh --config-only` to copy the files without package operations or service startup. This mode requires rsync.

Log out and back into Hyprland. Use **Super+I** for settings, **Super+W** for wallpapers, and **Super+F10** to switch bars.

| Path | Contents |
| --- | --- |
| [`.config/hypr/`](.config/hypr) | Hyprland Lua, bindings, rules, and scripts |
| [`.config/quickshell/`](.config/quickshell) | Desktop, bars, widgets, lock screen, and wallpaper tools |
| [`.config/43pr/`](.config/43pr) and [`.config/matugen/`](.config/matugen) | Theme engine, palettes, and app templates |
| [`.config/`](.config) | Rofi, Waybar, GTK, shells, Kitty, MPD, RMPC, Cava, and other app settings |
| [`assets/`](assets) | Genesis Glass and Bibata cursors, Monocraft, starter wallpaper, and licenses |
| [`extras/obsidian/`](extras/obsidian) | Genesis Hub starter vault with its CSS and plugins |
| [`extras/pokemon/`](extras/pokemon) and [`sddm/`](sddm) | Optional helpers and greeter setup |

Papirus, GTK themes, and complementary fonts install as packages. The theme engine generates accent-colored folder icons. The installer downloads pinned Asura and Serpantinum snapshots for the menu and edge integrations.

Open `~/Documents/Genesis Hub` as a vault in Obsidian and enable the bundled community plugins if prompted. Enter coordinates in the weather card for local forecasts. Browser and Spotify styling can be enabled in their respective apps. This public setup ships with a starter wallpaper and an empty vault for your notes.

## Desktop gallery

![Genesis desktop with translucent panels and an audio visualizer](docs/screenshots/desktop.webp)

| Feature | Demo |
| --- | --- |
| Appearance, Matugen colors, transparency, and window effects | [Appearance settings](docs/screenshots/appearance.webp) · [Performance settings](docs/screenshots/performance.webp) |
| Switchable desktop bars and islands | [Bar settings](docs/screenshots/bar.webp) · [Pocket notch](docs/screenshots/pocket-notch.webp) · [Workspace island](docs/screenshots/workspace-island.webp) · [System tray](docs/screenshots/system-tray.webp) |
| Desktop clock, lyrics, and visualizer settings | [Widget controls](docs/screenshots/widgets.webp) |
| Themed Rofi launcher | [Launcher](docs/screenshots/launcher.webp) · [Rofi settings](docs/screenshots/rofi.webp) |
| Wallpaper carousel, filters, and transitions | [Wallpaper picker](docs/screenshots/wallpapers.webp) |
| Media playback panel and equalizer | [Media panel](docs/screenshots/media.webp) |
| Drawing sidebar and customization | [Drawing canvas](docs/screenshots/sidebar.webp) · [Sidebar settings](docs/screenshots/sidepanel.webp) |
| Configurable shortcuts | [Shortcut sheet](docs/screenshots/shortcuts.webp) · [Keybind editor](docs/screenshots/keybinds.webp) |
| Session lock | [Lock screen](docs/screenshots/lock-screen.webp) |

The screenshots show a running Genesis desktop. Wallpaper choices in the gallery are examples. The release includes a separate starter wallpaper.

## Credits

Based on [43PR](https://github.com/43PR/dotfiles), with [Asura](https://github.com/rlucas25/ASURA-linux) and [Serpantinum](https://github.com/ilyamiro/serpantinum) integrations. The hub is adapted from [Komorebi](https://github.com/InlitX/Obsidian-Dashboard-Gallery). Cursor, type, and icon assets come from [Bibata](https://github.com/ful1e5/Bibata_Cursor), [Monocraft](https://github.com/IdreesInc/Monocraft), and [Tabler Icons](https://github.com/tabler/tabler-icons). The Genesis cursor recolor can be rebuilt with the scripts in [Hyprland](.config/hypr/scripts) and [43PR](.config/43pr/bin).

See the root [LICENSE](LICENSE), [asset notices](assets/licenses), and component licenses.
