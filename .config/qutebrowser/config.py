"""Genesis keyboard-first browser settings."""
import json
import os
from pathlib import Path

config.load_autoconfig()

cache = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache"))
try:
    palette = json.loads((cache / "43pr/effective-palette.json").read_text())
except (OSError, ValueError):
    palette = {}

background = palette.get("app_bg", "#080808")
panel = palette.get("app_panel", "#111111")
highlight = palette.get("highlight", "#252525")
foreground = palette.get("qs_text", "#eceff4")
accent = palette.get("qs_accent", "#eceff4")
ink = palette.get("cursor_text", "#080808")

c.fonts.default_family = ["Monocraft", "monospace"]
c.fonts.default_size = "11pt"
c.fonts.web.family.fixed = "Monocraft"
c.tabs.padding = {"top": 5, "bottom": 5, "left": 8, "right": 8}
c.tabs.favicons.show = "never"
c.tabs.title.format = "{index}: {audio}{current_title}"
c.auto_save.session = True
c.colors.webpage.darkmode.enabled = True
c.colors.webpage.darkmode.policy.images = "never"
config_root = Path(__file__).resolve().parent.parent
live_config = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config"))
try:
    desktop_theme = json.loads((live_config / "quickshell/state/hub.json").read_text()).get("themeType")
except (OSError, ValueError):
    desktop_theme = None

terminal_style = config_root / "vivaldi-matugen/web-extension/terminal.css"
monochrome_style = config_root / "qutebrowser/monochrome.css"
managed_styles = {str(terminal_style), str(monochrome_style)}
stylesheets = [path for path in (c.content.user_stylesheets or []) if str(path) not in managed_styles]
if terminal_style.is_file():
    stylesheets.append(str(terminal_style))
if desktop_theme == "terminal" and monochrome_style.is_file():
    stylesheets.append(str(monochrome_style))
c.content.user_stylesheets = stylesheets

c.content.blocking.enabled = True
c.content.blocking.method = "both"
c.colors.statusbar.normal.bg = background
c.colors.statusbar.normal.fg = foreground
c.colors.statusbar.command.bg = panel
c.colors.statusbar.command.fg = foreground
c.colors.tabs.bar.bg = background
c.colors.completion.fg = foreground
c.colors.completion.category.bg = background
c.colors.completion.category.fg = accent
c.colors.completion.item.selected.bg = highlight
c.colors.completion.item.selected.fg = accent
c.colors.completion.even.bg = background
c.colors.completion.odd.bg = panel
c.colors.hints.bg = accent
c.colors.hints.fg = ink
c.hints.border = f"1px solid {ink}"
for parity in ("odd", "even"):
    config.set(f"colors.tabs.{parity}.bg", panel)
    config.set(f"colors.tabs.{parity}.fg", foreground)
    config.set(f"colors.tabs.selected.{parity}.bg", highlight)
    config.set(f"colors.tabs.selected.{parity}.fg", accent)

config.bind("<Ctrl+l>", "cmd-set-text -s :open")
config.bind("<Ctrl+t>", "cmd-set-text -s :open -t")
config.bind("<Ctrl+w>", "tab-close")
config.bind("<Ctrl+Shift+t>", "undo")
config.bind("<Ctrl+k>", "cmd-set-text -s :buffer")
config.bind("<F5>", "reload")
config.bind(",t", "config-source")
