# Genesis Dotfiles

An Arch-based Hyprland desktop built on [43PR](https://github.com/43PR/dotfiles), with wallpaper-based Matugen colors, switchable status bars, a configurable dock, a dedicated TermOS desktop, and a keyboard-first launcher.

## Install

On an Arch-based system with Git, sudo, internet access, and a Hyprland build that supports Lua configuration, run this as your desktop user.

```bash
git clone --depth 1 https://github.com/KeshavCode001/genesis-dotfiles.git ~/genesis-dotfiles && bash ~/genesis-dotfiles/install.sh
```

The same installer is available through curl.

```bash
curl -fsSL https://raw.githubusercontent.com/KeshavCode001/genesis-dotfiles/main/install-curl.sh | bash
```

The installer upgrades Arch packages and installs the dependencies in [packages.txt](packages.txt) through pacman and an AUR helper. It copies configs into place and saves replaced files under `~/.genesis-backup.*`. Run `bash install.sh --config-only` to copy the files without package operations or service startup. This mode requires rsync. Use `bash install.sh --packages-only` to install system packages and build the Genesis terminal apps without deploying the desktop configs. The full installer builds the patched TermOS, UTUI, and RMPC clients and installs Codex CLI. Both system packages and source builds can take a while. Supported release binaries for Calinator, Flow, and TubeTUI install on x86-64.

Log out and back into Hyprland. Use **Super+I** for settings, **Super+W** for wallpapers, and **Super+F10** to switch bars. **Super+Ctrl+Space** opens the action palette for window switching by app, title or workspace, Obsidian note search, MPD queueing, and browser tab search.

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

Open `~/Documents/Genesis Hub` as a vault in Obsidian and enable the bundled community plugins if prompted. Enter coordinates in the weather card for local forecasts. The bundled vault starts empty so you can add your own notes.

## Desktop presets and controls

- **Terminal mode** uses square panels, a compact launcher, a bar that follows window opacity, monochrome website styling, and independently adjustable window, workspace, and panel animations. **Super+Ctrl+Enter** opens the fullscreen TermOS session. Its dock can launch RMPC, Browsh, UTUI, and Codex CLI. Lumon and Generals are available from the TermOS app list.
- **Settings** includes a searchable sidebar, theme mode and palette selection, wallpaper transitions, pure black surfaces, ANSI colors, palette export and inspection, plus shortcuts to the lock screen, calendar, screenshot options, power menu, sidebar, and more.
- **Settings → Dock** configures placement, app pins, running apps, labels, icon size, opacity and reserved space.
- **Terminal wallpapers** use **F5** for a fullscreen preview, **F6** to favorite, **F7** for favorites, and **F8** to browse and import stills from `~/Pictures/Wallpapers` as grayscale copies. The repo bundles the Terminal wallpaper collection, and the full installer downloads the general wallpaper collection to `~/Pictures/Wallpapers`.
- **RMPC** provides the album art, lyrics, Cava spectrum and hover-aware panels. Add owned media and optional LRC lyric files to `~/Music`, then run `mpc update`. The installer starts MPD and its MPRIS bridge.

## Browser extensions and accounts

**Vivaldi.** The installer copies the Genesis Matugen extension and starts its local palette service. Open `vivaldi://extensions`, enable **Developer mode**, choose **Load unpacked**, and select `~/.config/vivaldi-matugen/web-extension`. Refresh your open tabs. Along with square corners and keyboard focus outlines, Terminal mode neutralizes page UI colors while retaining image and video colors.

**qutebrowser.** The installer enables the shared square-corner sheet and a media-preserving monochrome interface stylesheet for Terminal mode. The default dark-mode image policy leaves photos alone. The keybind cheatsheet includes a separate qutebrowser section.

**Obsidian and VS Code.** The installer ships a starter vault, its community plugins, and the Genesis VS Code theme. Enable Obsidian community plugins after opening the vault.

**UTUI, Codex and Spotify.** Use the apps' own account setup if you want to sign in. The installer does not ship profiles, cookies, API keys, music, or private notes.

## Sekai Pop visuals

Sekai Pop uses warm paper in light mode and slate blue in dark mode, with wallpaper-tinted accents, thick offset edges, and framed popup and launcher controls. The visual direction draws on [Bruteon](https://github.com/Darkkal44/Bruteon/) and uses Genesis components.

For mode-specific Vivaldi website styling, load `terminal-web-extension` and `sekai-web-extension` from `~/.config/vivaldi-matugen/` using Load unpacked. Both switch their effects automatically with the desktop preset.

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

The screenshots show a running Genesis desktop. Wallpaper choices in the gallery are examples. The full installer downloads the [wallpaper and Pocket Notch packs](https://github.com/KeshavCode001/genesis-dotfiles/releases/tag/v1.1.0) and verifies their SHA-256 checksums. It preserves existing local wallpapers and sprite files. The wallpaper download is about 1 GiB.

Pocket Notch installs with animated sprites, official artwork, names, and types for 1,025 Pokémon. The installer also fetches Pokédex entries, evolution data, and cries from the upstream services. If a metadata service is unavailable, retry with `~/.local/bin/poke-fetch-all --metadata-only`.

### v1.1 desktop changes

- Minimal and Sekai Pop use 35% opacity for bar-linked panels. Terminal follows the window opacity control.
- Minimal uses Asura's bar-attached launcher with curved joins, a two-way slide, Monocraft, configurable rows and icons, and a matching opacity picker.
- The overview has matching Tasks and Calendar surfaces and an animated vinyl player with a seek ring.
- Ctrl+scroll over Waybar workspaces cycles to the media visualizer with album art. Active capture adds an elapsed timer and desktop audio visualizer.
- Settings Hub hover tilt and the Berserk Fastfetch artwork are included.

## Credits

Based on [43PR](https://github.com/43PR/dotfiles), with [Asura](https://github.com/rlucas25/ASURA-linux) and [Serpantinum](https://github.com/ilyamiro/serpantinum) integrations. The hub is adapted from [Komorebi](https://github.com/InlitX/Obsidian-Dashboard-Gallery). Cursor, type, and icon assets come from [Bibata](https://github.com/ful1e5/Bibata_Cursor), [Monocraft](https://github.com/IdreesInc/Monocraft), and [Tabler Icons](https://github.com/tabler/tabler-icons). The Genesis cursor recolor can be rebuilt with the scripts in [Hyprland](.config/hypr/scripts) and [43PR](.config/43pr/bin).

See the root [LICENSE](LICENSE), [asset notices](assets/licenses), and component licenses.
