"""Apply the 43PR palette to installed desktop applications."""
import colorsys
import configparser
import json
import os
import re
import shutil
import subprocess
from pathlib import Path


def vscode_setting(raw, key, update):
    """Update one setting while preserving the surrounding JSONC."""
    tokens = [
        match for match in re.finditer(
            r'"(?:[^"\\]|\\.)*"|//[^\r\n]*|/\*[\s\S]*?\*/|[{}\[\],:]|[^\s{}\[\],:"/\ufeff]+|[^\s\ufeff]',
            raw,
        )
        if not match[0].startswith(("//", "/*"))
    ]
    values = [token[0] for token in tokens]
    clean = " ".join(value for i, value in enumerate(values)
                     if not (value == "," and values[i+1:i+2] in (["}"], ["]"])))
    settings = json.loads(clean)
    if not isinstance(settings, dict):
        raise ValueError("VS Code settings must be a JSONC object")

    value = update(settings.get(key))
    if key in settings and value == settings[key]:
        return raw
    newline = "\r\n" if "\r\n" in raw else "\n"
    indent_match = re.match(r"[ \t]*(?:\r?\n)([ \t]+)", raw[tokens[0].end():])
    indent = indent_match[1] if indent_match else "    "
    replacement = (newline + indent).join(json.dumps(value, indent=4).splitlines())
    depth = 0
    existing = None
    for i, value in enumerate(values):
        if value in ("{", "["):
            depth += 1
        elif value in ("}", "]"):
            depth -= 1
        elif (depth == 1 and values[i+1:i+2] == [":"] and value.startswith('"')
              and json.loads(value) == key):
            existing = i + 2
    if existing is not None:
        end = existing
        if values[existing] in ("{", "["):
            nested = 1
            while nested:
                end += 1
                if values[end] in ("{", "["):
                    nested += 1
                elif values[end] in ("}", "]"):
                    nested -= 1
        return raw[:tokens[existing].start()] + replacement + raw[tokens[end].end():]

    start = tokens[0].end()
    tail = raw[start:]
    comma = "," if values[1] != "}" else ""
    separator = "" if re.match(r"[ \t]*\r?\n", tail) else newline
    return raw[:start] + newline + indent + json.dumps(key) + ": " + replacement + comma + separator + tail


def current_app_style(cfg):
    shell = cfg / "quickshell"
    try:
        hub = json.loads((shell / "state/hub.json").read_text())
        choice = hub.get("themeType")
        preset = json.loads((shell / "theme-types.json").read_text()).get(choice, {})
        options = preset | hub.get("themeOverrides", {}).get(choice, {})
        radius = preset.get("radius", 8)
        return choice, max(0, min(36, int(radius))), max(0, min(8, int(options.get("stroke", 1))))
    except (OSError, ValueError, TypeError):
        return None, 0, 1


def desktop_font(cfg):
    shell = cfg / "quickshell"
    choice, _, _ = current_app_style(cfg)
    try:
        preset = json.loads((shell / "theme-types.json").read_text())[choice or "minimal"]
        return preset["fontFamily"], preset["fontWeight"]
    except (OSError, ValueError, KeyError, TypeError):
        return "Roboto Serif", 700


def framed_css(cfg, selector, accent, secondary):
    choice, _, width = current_app_style(cfg)
    if choice == "terminal":
        return f"{selector} {{ box-shadow: inset 0 -{width}px {accent} !important; }}\n"
    if choice != "sekai":
        return ""
    return f"""
{selector} {{
    box-shadow: inset 0 0 0 {width}px {accent}, inset -{width * 2}px -{width * 2}px {accent} !important;
}}
"""


def vivaldi_side_frames(cfg, accent, secondary):
    choice, _, width = current_app_style(cfg)
    if choice != "sekai":
        return ""
    return f"""
#browser #tabs-tabbar-container:is(.left, .right),
#browser #tabs-tabbar-container:has(#tabs-container:is(.left, .right)),
#browser #panels-container {{
    align-self: stretch;
    margin: 0 !important;
    padding-bottom: 0 !important;
    bottom: 0 !important;
}}
#browser #tabs-tabbar-container:is(.left, .right)::after,
#browser #tabs-tabbar-container:has(#tabs-container:is(.left, .right))::after,
#browser:is(.tabs-left, .tabs-right) #tabs-tabbar-container::after,
#browser #tabs-container:is(.left, .right):not(#tabs-tabbar-container #tabs-container)::after {{
    content: "" !important;
    position: absolute;
    inset: 0;
    z-index: 100;
    box-sizing: border-box;
    pointer-events: none;
    border-radius: inherit;
    box-shadow: inset -{width * 2}px -{width * 2}px {accent},
                inset 0 0 0 {width}px {accent};
}}
#browser:is(.tabs-left, .tabs-right) #tabs-tabbar-container {{
    margin-block-end: 0 !important;
    padding-block-end: 0 !important;
    bottom: 0 !important;
}}
#browser #panels-container {{
    box-shadow: inset 0 0 0 {width}px {accent} !important;
}}
#browser #tabs-container:is(.left, .right) {{
    margin-block-end: 0 !important;
    padding-block-end: 0 !important;
}}
#browser #tabs-container:is(.left, .right):not(#tabs-tabbar-container #tabs-container) {{
    position: relative;
}}
#browser #main, #browser .inner, #browser #webview-container {{
    margin: 0 !important;
    padding: 0 !important;
}}
#browser.unified-ui:not(.is-settingspage, .first-start) #webpage-stack:not(:has(.tiled.visible)) {{
    padding: 0 !important;
}}
"""


def vivaldi_chrome(cfg, accent, secondary):
    choice, radius, stroke = current_app_style(cfg)
    family, weight = desktop_font(cfg)
    typeface = f'#browser {{ font-family: "{family}", sans-serif !important; font-weight: {weight}; }}\n'
    typeface += f':root {{ --genesis-font-family: "{family}"; --genesis-font-weight: {weight}; }}\n'
    if choice == "terminal":
        typeface += f"""
#browser :is(button, input, select, textarea, label, .tab .title, .UrlBar-AddressField,
             .panel-header, .dashboard-widget, .omni-dropdown, .bookmark-bar) {{
    font-family: "{family}", monospace !important;
    font-weight: {weight} !important;
}}
"""

    if choice:
        typeface += f':root {{ --genesis-desktop-mode: {choice}; }}\n'
    typeface += f"""
#browser :is(.UrlBar-AddressField, .dashboard-widget, .omni-dropdown, .menu, .dialog, .DownloadPopup) {{
    border-radius: {radius}px !important;
}}
"""
    if choice != "terminal":
        return typeface + framed_css(
            cfg, "#browser :is(.mainbar, .bookmark-bar, .toolbar-statusbar, .omni-dropdown)",
            accent, secondary,
        ) + vivaldi_side_frames(cfg, accent, secondary) + (f"""
#browser .startpage .dashboard-widget {{
    --genesis-widget-line: color-mix(in srgb, {accent} 75%, var(--colorBg));
    box-sizing: border-box;
    border: solid var(--genesis-widget-line) !important;
    border-width: {stroke}px {stroke + bool(stroke)}px {stroke + bool(stroke)}px {stroke}px !important;
    box-shadow: none !important;
}}
#browser .startpage .dashboard-widget:is(:hover, :focus-within) {{
    --genesis-widget-line: {accent};
}}
""" if choice == "sekai" else "")

    # Use the compositor's window opacity once, with the same fill on every panel.
    return typeface + f"""
#browser {{
    --genesis-terminal-fill: var(--colorBg);
    --genesis-terminal-line: color-mix(in srgb, {accent} 58%, var(--colorBg));
    --genesis-terminal-frame: inset 0 0 0 {stroke}px var(--genesis-terminal-line);
    background: var(--genesis-terminal-fill) !important;
}}
#browser :is(#header, .mainbar, .bookmark-bar, .toolbar-statusbar, #tabs-tabbar-container,
             #tabs-container, #panels-container, #switch, .panel-group, .panel, .panel-header,
             #webview-container, .startpage, .dashboard-widget, .omni-dropdown, .vivaldi-settings,
             .settings-sidebar, .settings-content, .menu, .dialog, .DownloadPopup) {{
    background: var(--genesis-terminal-fill) !important;
    border-radius: 0 !important;
}}
#browser :is(#header, .mainbar, .bookmark-bar, .toolbar-statusbar, #tabs-tabbar-container,
             #panels-container, #switch, .panel, .dashboard-widget, .omni-dropdown,
             .settings-sidebar, .settings-content, .menu, .dialog, .DownloadPopup) {{
    box-shadow: var(--genesis-terminal-frame) !important;
}}
#browser #webview-container {{
    outline: {stroke}px solid var(--genesis-terminal-line);
    outline-offset: -{stroke}px;
}}
#browser :is(.tab, .UrlBar-AddressField, .ToolbarButton-Button, .panel button) {{
    border-radius: 0 !important;
}}
#browser :is(.UrlBar-AddressField, .omni-dropdown, .tab .title, .panel-header) {{
    font-family: "{family}", sans-serif !important;
    font-weight: {weight} !important;
}}
#browser .UrlBar-AddressField {{
    background: var(--genesis-terminal-fill) !important;
    box-shadow: var(--genesis-terminal-frame) !important;
}}
#browser :is(.tab.active, .ToolbarButton-Button.button-pressed),
#browser .UrlBar-AddressField:focus-within {{
    box-shadow: inset 0 -{max(1, stroke) * 2}px {accent}, var(--genesis-terminal-frame) !important;
}}
#browser :is(button, input, a, [tabindex]):focus-visible {{
    outline: 1px solid {accent};
    outline-offset: -1px;
}}
"""


def pure_black_surfaces(palette):
    if palette["bg"].lower() == "#000000":
        return palette | {"panel": "#000000", "card": "#101010",
                          "hover": "#191919", "highlight": "#242424"}
    return palette


def vscode(cfg, palette, write):
    palette = pure_black_surfaces(palette)
    settings = cfg / "Code/User/settings.json"
    if not settings.is_file():
        return

    title = "43PR Wallpaper"
    extension = Path.home() / ".vscode/extensions/43pr.wallpaper-theme-1.0.0"
    manifest = json.dumps({
        "name": "wallpaper-theme", "publisher": "43pr", "displayName": title,
        "version": "1.0.0", "engines": {"vscode": "^1.74.0"},
        "contributes": {"themes": [{"label": title, "uiTheme": palette["ui"],
                                   "path": "./theme.json", "_watch": True}]},
    }, indent=2) + "\n"
    colors = {
        "editor.background": "bg", "editor.foreground": "fg",
        "editorLineNumber.foreground": "fg_muted", "editorLineNumber.activeForeground": "accent",
        "activityBar.background": "panel", "activityBar.foreground": "accent",
        "sideBar.background": "panel", "sideBar.foreground": "fg",
        "editorGroupHeader.tabsBackground": "panel", "tab.activeBackground": "bg",
        "tab.inactiveBackground": "panel",
        "titleBar.activeBackground": "panel", "titleBar.activeForeground": "fg",
        "titleBar.inactiveBackground": "panel", "titleBar.inactiveForeground": "fg_muted",
        "commandCenter.background": "card", "commandCenter.foreground": "fg",
        "statusBar.background": "bg", "statusBar.foreground": "fg",
        "statusBar.noFolderBackground": "bg", "statusBar.noFolderForeground": "fg",
        "statusBar.debuggingBackground": "bg", "statusBar.debuggingForeground": "fg",
        "statusBarItem.remoteBackground": "bg", "statusBarItem.remoteForeground": "fg",
        "statusBarItem.prominentBackground": "bg", "statusBarItem.prominentForeground": "fg",
        "terminal.background": "bg", "terminal.foreground": "fg",
        "sideBarSectionHeader.background": "card", "sideBarSectionHeader.foreground": "fg",
        "editorGroupHeader.noTabsBackground": "panel",
        "editorWidget.background": "card", "editorHoverWidget.background": "card",
        "editorSuggestWidget.background": "card", "quickInput.background": "card",
        "dropdown.background": "card", "menu.background": "panel",
        "chat.requestBubbleBackground": "card",
        "modernEditorTab.activeBackground": "bg", "modernEditorTab.inactiveBackground": "panel",
        "input.background": "card", "input.foreground": "fg", "focusBorder": "accent",
        "button.background": "accent", "button.foreground": "bg", "textLink.foreground": "accent",
        "list.activeSelectionBackground": "hover", "list.activeSelectionForeground": "fg",
        "list.hoverBackground": "hover", "panel.background": "panel",
        "terminalCursor.foreground": "accent",
    }
    tokens = {
        "comment": "fg_muted", "keyword, storage": "accent", "string": "secondary",
        "constant.numeric, constant.language": "highlight", "entity.name.function": "accent",
        "entity.name.type": "highlight", "invalid": "danger",
    }
    background = palette["bg"]
    transparent = "#00000000"
    workbench = {
        key: background if key.lower().endswith("background") else palette[role]
        for key, role in colors.items()
    }
    workbench["button.foreground"] = palette["accent"]
    workbench.update(dict.fromkeys((
        "activityBar.border", "sideBar.border", "sideBarSectionHeader.border",
        "editorGroup.border", "editorGroupHeader.tabsBorder", "editorGroupHeader.border",
        "panel.border", "titleBar.border", "statusBar.border", "statusBar.noFolderBorder",
        "statusBar.debuggingBorder", "terminal.border", "sideBySideEditor.horizontalBorder",
        "sideBySideEditor.verticalBorder", "menu.border", "editorWidget.border",
        "editorOverviewRuler.border", "surface.border", "editor.border", "modernPanel.border",
        "modernActivityBar.border", "commandCenter.border",
        "tab.border", "tab.activeBorder", "tab.activeBorderTop",
        "tab.unfocusedActiveBorderTop", "panelTitle.activeBorder", "activityBar.activeBorder",
        "input.border", "dropdown.border", "widget.border",
        "commandCenter.activeBorder", "tab.hoverBorder", "tab.unfocusedHoverBorder",
        "toolbar.hoverOutline", "modernSash.gripForeground", "contrastBorder",
        "window.activeBorder", "window.inactiveBorder",
    ), transparent))
    workbench.update(dict.fromkeys((
        "list.hoverBackground", "tab.hoverBackground", "tab.unfocusedHoverBackground",
        "menubar.selectionBackground", "list.dropBackground",
        "modernEditorTab.hoverBackground", "modernEditorTab.activeHoverBackground",
        "modernTab.hoverBackground", "modernActivityBarItem.hoverBackground",
        "modernActivityBar.hoverBackground", "commandCenter.activeBackground",
        "statusBarItem.hoverBackground",
        "statusBarItem.compactHoverBackground", "statusBarItem.remoteHoverBackground",
        "statusBarItem.prominentHoverBackground",
        "toolbar.hoverBackground", "settings.rowHoverBackground",
        "modernEditorTab.hoverActionBackground", "modernEditorTab.activeHoverActionBackground",
        "chat.requestBubbleHoverBackground", "list.activeSelectionBackground",
        "list.inactiveSelectionBackground", "list.focusBackground", "toolbar.activeBackground",
        "menu.selectionBackground", "quickInputList.focusBackground",
        "modernActivityBarItem.activeBackground", "activityBar.activeBackground",
        "button.hoverBackground", "surface.background", "modernUI.shellBackground",
        "modernUI.inactiveShellBackground", "statusBar.inactiveBackground",
        "tab.unfocusedActiveBackground", "tab.unfocusedInactiveBackground",
        "editorGutter.background", "minimap.background", "breadcrumb.background",
        "editor.lineHighlightBackground", "modernActivityBar.activeBackground",
        "modernActivityBar.inactiveBackground", "modernTab.activeBackground",
        "panelSectionHeader.background", "sideBarStickyScroll.background",
        "editorStickyScroll.background", "terminalStickyScroll.background",
    ), background))
    workbench.update(dict.fromkeys((
        "list.highlightForeground", "list.hoverForeground", "tab.hoverForeground",
        "tab.unfocusedHoverForeground", "modernActivityBarItem.hoverForeground",
        "modernActivityBar.hoverForeground", "modernEditorTab.hoverForeground",
        "modernTab.hoverForeground", "menubar.selectionForeground",
        "commandCenter.activeForeground", "statusBarItem.hoverForeground",
        "statusBarItem.remoteHoverForeground", "statusBarItem.prominentHoverForeground",
        "list.activeSelectionForeground", "list.inactiveSelectionForeground",
        "list.focusForeground", "quickInputList.focusForeground", "menu.selectionForeground",
        "modernActivityBarItem.activeForeground",
    ), palette["accent"]))
    choice, radius, stroke = current_app_style(cfg)
    if choice == "sekai":
        workbench.update(dict.fromkeys((
            "sideBar.border", "activityBar.border", "editorGroup.border", "panel.border",
            "modernPanel.border", "surface.border", "titleBar.border", "statusBar.border",
        ), palette["accent"] if stroke else transparent))
        workbench["tab.activeBorderTop"] = palette["secondary"] if stroke else transparent
    if choice == "terminal":
        workbench.update(dict.fromkeys((
            "sideBar.border", "activityBar.border", "editorGroup.border",
            "panel.border", "titleBar.border", "statusBar.border",
        ), palette["border"] if stroke else transparent))
        workbench.update(dict.fromkeys((
            "focusBorder", "quickInputList.focusOutline", "tab.activeBorderTop",
        ), palette["accent"]))
        workbench.update({
            key: palette[colors[key]] for key in (
                "activityBar.background", "sideBar.background", "sideBarSectionHeader.background",
                "editorGroupHeader.tabsBackground", "titleBar.activeBackground", "panel.background",
                "tab.inactiveBackground", "commandCenter.background", "quickInput.background",
                "input.background", "dropdown.background", "menu.background",
            )
        })
        workbench.update({
            "statusBar.background": palette["card"],
            "statusBar.noFolderBackground": palette["card"],
            "activityBar.activeBorder": palette["accent"],
            "panelTitle.activeBorder": palette["accent"],
            "sideBarSectionHeader.foreground": palette["accent"],
            "list.hoverBackground": palette["hover"],
            "list.activeSelectionBackground": palette["highlight"],
            "quickInputList.focusBackground": palette["highlight"],
            "menu.selectionBackground": palette["highlight"],
            "editor.lineHighlightBackground": palette["panel"],
            "terminal.border": palette["border"],
            "terminal.background": palette["bg"],
            "statusBarItem.hoverBackground": palette["highlight"],
        })
        workbench.update(dict.fromkeys((
            "input.border", "dropdown.border", "menu.border", "widget.border",
            "commandCenter.border", "sideBarSectionHeader.border",
        ), palette["border"]))
    # Keep the editor calm and make navigation, inputs, and active tabs easier to read.
    line = palette["border"]
    workbench.update(dict.fromkeys((
        "sideBar.border", "panel.border", "editorGroup.border", "editor.border",
        "surface.border", "modernPanel.border", "modernActivityBar.border",
        "activityBar.border", "titleBar.border", "statusBar.border", "terminal.border",
        "sideBarSectionHeader.border", "editorGroupHeader.tabsBorder", "panelSection.border",
        "widget.border", "editorWidget.border", "input.border", "dropdown.border", "menu.border",
        "commandCenter.border",
    ), line))
    workbench.update({
        "surface.background": palette["panel"],
        "modernUI.shellBackground": palette["bg"],
        "activityBar.background": palette["panel"],
        "sideBar.background": palette["panel"],
        "panel.background": palette["panel"],
        "editorGroupHeader.tabsBackground": palette["panel"],
        "statusBar.background": palette["panel"],
        "editor.background": palette["bg"],
        "editorWidget.background": palette["card"],
        "editorSuggestWidget.background": palette["card"],
        "quickInput.background": palette["card"],
        "tab.activeBackground": palette["card"],
        "tab.activeBorderTop": palette["accent"],
        "tab.hoverBackground": palette["hover"],
        "modernEditorTab.activeBackground": palette["card"],
        "modernEditorTab.activeHoverBackground": palette["hover"],
        "panelTitle.activeBorder": palette["accent"],
        "list.hoverBackground": palette["hover"],
        "list.activeSelectionBackground": palette["highlight"],
        "quickInputList.focusBackground": palette["highlight"],
        "sash.hoverBorder": palette["accent"],
        "button.background": palette["accent"],
        "button.foreground": palette["bg"],
        "button.hoverBackground": palette["secondary"],
    })
    if choice == "sekai" and stroke:
        workbench["tab.activeBorderTop"] = palette["secondary"]
    token_colors = [
        {"scope": scope.split(", "), "settings": {"foreground": palette[role]}}
        for scope, role in tokens.items()
    ]
    theme_json = json.dumps({
        "name": title, "colors": workbench, "tokenColors": token_colors,
    }, indent=2) + "\n"

    # Updating settings lets open windows receive palette changes immediately,
    # even when their extension registry still has the previous manifest cached.
    for path, content in ((extension / "theme.json", theme_json), (extension / "package.json", manifest)):
        if not path.is_file() or path.read_text() != content:
            write(path, content)
    with settings.open(newline="") as file:
        raw = file.read()
    family, weight = desktop_font(cfg)
    updated = vscode_setting(raw, "workbench.colorTheme", lambda _: title)
    updated = vscode_setting(updated, "editor.fontFamily", lambda _: f"'{family}', monospace")
    updated = vscode_setting(updated, "editor.fontWeight", lambda _: str(weight))
    updated = vscode_setting(updated, "chat.fontFamily", lambda _: f"'{family}', monospace")
    updated = vscode_setting(updated, "chat.editor.fontFamily", lambda _: f"'{family}', monospace")
    updated = vscode_setting(updated, "chat.editor.fontWeight", lambda _: str(weight))
    updated = vscode_setting(updated, "terminal.integrated.fontFamily", lambda _: family)
    updated = vscode_setting(updated, "terminal.integrated.fontWeight", lambda _: "bold" if weight == 700 else "normal")
    updated = vscode_setting(updated, "window.titleBarStyle", lambda _: "custom")
    for key in ("editor.smoothScrolling", "workbench.list.smoothScrolling",
                "terminal.integrated.smoothScrolling"):
        updated = vscode_setting(updated, key, lambda current: True if current is None else current)
    updated = vscode_setting(updated, "window.commandCenter", lambda _: True)
    updated = vscode_setting(updated, "workbench.experimental.modernUI", lambda _: True)
    # Pre-1.147 builds use Compact mode for square pane edges.
    application = Path("/usr/share/code/resources/app/package.json")
    version = json.loads(application.read_text()).get("version", "") if application.is_file() else ""
    match = re.match(r"(\d+)\.(\d+)", version)
    sized_panes = match is not None and tuple(map(int, match.groups())) >= (1, 147)
    updated = vscode_setting(updated, "window.density.layout", lambda _: "default" if sized_panes else "compact")
    updated = vscode_setting(updated, "workbench.sizeCustomizations",
                             lambda old: (old if isinstance(old, dict) else {})
                             | {"panels.cornerRadius": min(radius, 8) if choice else 0, "panels.spacing": 0})
    updated = vscode_setting(updated, "workbench.sideBar.location", lambda _: "left")
    updated = vscode_setting(updated, "workbench.activityBar.location", lambda _: "default")
    updated = vscode_setting(updated, "workbench.secondarySideBar.defaultVisibility", lambda _: "visible")
    updated = vscode_setting(updated, "workbench.panel.defaultLocation", lambda _: "bottom")
    updated = vscode_setting(updated, "workbench.statusBar.visible", lambda _: True)
    updated = vscode_setting(updated, "workbench.experimental.modernUIEditorTabStyle", lambda _: "connected")
    updated = vscode_setting(updated, "workbench.modernUIFrostedGlass", lambda _: False)
    scope = f"[{title}]"

    def override(current, values):
        current = current if isinstance(current, dict) else {}
        existing = current.get(scope)
        existing = existing if isinstance(existing, dict) else {}
        return current | {scope: existing | values}

    updated = vscode_setting(updated, "workbench.colorCustomizations",
                             lambda current: override(current, workbench))
    updated = vscode_setting(updated, "editor.tokenColorCustomizations",
                             lambda current: override(current, {"textMateRules": token_colors}))
    if updated != raw:
        write(settings, updated)


def neutral_surfaces(palette):
    neutral = {}
    for role in ("bg", "panel", "card", "hover"):
        r, g, b = bytes.fromhex(palette[role].lstrip("#"))
        level = round(.2126 * r + .7152 * g + .0722 * b)
        neutral[role] = "#" + f"{level:02x}" * 3
    return palette | neutral


def discord(cfg, palette):
    palette = pure_black_surfaces(neutral_surfaces(palette))
    roles = {
        "bg-1": "hover", "bg-2": "card", "bg-3": "panel", "bg-4": "bg",
        "text-0": "bg", "text-1": "fg", "text-2": "fg", "text-3": "fg", "text-4": "fg_dim",
        "text-5": "fg_muted", "accent-1": "secondary", "accent-2": "accent",
        "accent-3": "accent", "accent-4": "highlight", "accent-5": "secondary",
        "background-primary": "bg", "background-secondary": "panel",
        "background-tertiary": "card", "background-floating": "card",
        "bg-base-primary": "bg", "bg-base-secondary": "panel", "bg-base-tertiary": "card",
        "text-normal": "fg", "text-muted": "fg_muted", "text-link": "accent",
        "brand-500": "accent",
        "background-base-lowest": "bg", "background-base-lower": "panel",
        "background-surface-low": "panel", "background-surface-high": "card",
        "background-surface-higher": "card", "background-surface-highest": "card",
        "background-base-low": "card", "text-default": "fg",
    }
    start, end = "/* BEGIN 43PR WALLPAPER */", "/* END 43PR WALLPAPER */"
    declarations = "\n".join(f"    --{key}: {palette[role]} !important;" for key, role in roles.items())
    block = f"{start}\n:root, body, .theme-dark, .theme-light {{\n{declarations}\n}}\n"
    choice, radius, stroke = current_app_style(cfg)
    family, weight = desktop_font(cfg)
    block += f"""
:root, body, .theme-dark, .theme-light {{
    --font-primary: "{family}", sans-serif !important;
    --font-display: "{family}", sans-serif !important;
    --font-code: "{family}", monospace !important;
    --font-weight-normal: {weight} !important;
    font-weight: {weight};
}}
"""
    if choice != "sekai":
        block += f"""
#app-mount :is([class^="sidebar_"], [class*=" sidebar_"], [class^="chat_"],
              [class*=" chat_"], [class*="membersWrap_"], [class*="panels_"],
              [class*="messagesWrapper_"], [class*="channelTextArea_"], [class*="sidebarList_"],
              [class*="chatContent_"], [class*="container_"][role="main"],
              [class*="members_"], [class*="membersWrap_"], [class*="peopleColumn_"],
              [class*="nowPlayingColumn_"], [class*="privateChannels_"],
              [class*="guilds_"], [class*="userPanelOuter_"], [class*="title_"],
              [class*="container_"] > [class*="scroller_"],
              [class*="searchBar_"], [class*="searchBarComponent_"],
              [class*="searchBox_"], [class*="searchBarContainer_"],
              [class*="search_"] > [class*="container_"],
              [class*="searchBar_"] :is(input, button, [role="combobox"], [contenteditable="true"]),
              [class*="searchBox_"] :is(input, button, [role="combobox"])) {{
    border-radius: {radius}px !important;
}}
"""
    headers = (
        '[class*="container_zrUwGA"] > [class*="container_ybUK7Z"], '
        '[class*="container_FrbQJp"] > [class*="container_ybUK7Z"], '
        '[class*="subtitleContainer_"], [class*="membersWrap_"] > [class*="container_"]'
    )
    block += f"""
#app-mount :is({headers}),
#app-mount :is({headers})::before,
#app-mount :is({headers}) > :is([class*="upperContainer_"], [class*="themed_"]),
#app-mount :is([class*="searchBar_"], [class*="searchBox_"])::before {{
    border-radius: {radius}px !important;
}}
"""
    if choice == "terminal":
        block += f"""
#app-mount :is([class*="sidebarList_"], [class*="membersWrap_"], [class*="peopleColumn_"]) {{
    background-color: var(--background-base-lower) !important;
    box-shadow: inset 0 0 0 1px {palette["border"]} !important;
}}
#app-mount :is([class*="subtitleContainer_"], [class*="channelTextArea_"], [class*="searchBar_"],
              [role="menu"]) {{
    background-color: var(--background-floating) !important;
    border-radius: 0 !important;
    box-shadow: inset 0 0 0 1px {palette["border"]} !important;
}}
#app-mount [role="menuitem"] {{ border-radius: 0 !important; }}
#app-mount :is([aria-current="page"], [role="menuitem"]:focus-visible,
              [class*="channelTextArea_"]:focus-within) {{
    box-shadow: inset 2px 0 var(--accent-2) !important;
}}
"""
    if choice == "sekai":
        block += f"""
:root, body, .theme-dark, .theme-light {{
    --border-thickness: {stroke}px !important;
    --border: color-mix(in srgb, {palette["accent"]} 62%, {palette["panel"]}) !important;
    --border-light: color-mix(in srgb, {palette["accent"]} 32%, {palette["panel"]}) !important;
    --border-hover: {palette["accent"]} !important;
    --border-subtle: var(--border-light) !important;
    --border-normal: var(--border) !important;
    --bg-floating: {palette["card"]} !important;
}}
#app-mount :is([class^="guilds_"], [class^="sidebarList_"], [class^="membersWrap_"], [class^="panels_"],
              [class^="messagesWrapper_"], [class^="subtitleContainer_"], [class^="channelTextArea_"],
              [class*=" guilds_"], [class*=" sidebarList_"], [class*=" membersWrap_"], [class*=" panels_"],
              [class*=" messagesWrapper_"], [class*=" subtitleContainer_"], [class*=" channelTextArea_"]) {{
    --genesis-frame-line: var(--border);
    outline: none !important;
    box-shadow: inset 0 0 0 {stroke}px var(--genesis-frame-line),
                inset -{stroke * 2}px 0 var(--genesis-frame-line),
                inset 0 -{stroke * 2}px var(--genesis-frame-line) !important;
    border-radius: {radius}px;
}}
#app-mount :is([class^="guilds_"], [class^="sidebarList_"], [class^="membersWrap_"], [class^="panels_"],
              [class^="messagesWrapper_"], [class^="subtitleContainer_"], [class^="channelTextArea_"],
              [class*=" guilds_"], [class*=" sidebarList_"], [class*=" membersWrap_"], [class*=" panels_"],
              [class*=" messagesWrapper_"], [class*=" subtitleContainer_"], [class*=" channelTextArea_"]):is(:hover, :focus-within) {{
    --genesis-frame-line: color-mix(in srgb, var(--border-hover) 62%, white);
}}
"""
        block += """
#app-mount :is(button, a, [role="button"], [role="menuitem"]):focus-visible {
    outline: 1px solid var(--accent-2);
    outline-offset: -2px;
}
"""
    block += end + "\n"
    for client in ("Vencord", "Equicord", "vesktop", "equibop"):
        for css in (cfg / client / "settings").glob("*[cC][sS][sS].css"):
            if css.name.lower() != "quickcss.css":
                continue
            raw = css.read_text()
            updated = re.sub(re.escape(start) + r".*?" + re.escape(end), "", raw, flags=re.S).rstrip()
            updated = updated + "\n\n" + block
            if updated != raw:
                # Vencord watches QuickCSS by inode, so replacing the file
                # leaves the running client watching the old one.
                css.write_text(updated)


def spotify(cfg, palette, write):
    root = cfg / "spicetify"
    settings = configparser.ConfigParser(interpolation=None)
    settings.read(root / "config-xpui.ini")
    if settings.get("Setting", "current_theme", fallback="") != "marketplace":
        return

    roles = {
        "main": "bg", "sidebar": "panel", "player": "panel", "card": "card",
        "main-elevated": "panel", "text": "fg", "subtext": "fg_dim",
        "button": "accent", "button-active": "accent", "button-disabled": "fg_muted",
        "selected-row": "fg", "tab-active": "hover", "highlight": "hover",
        "highlight-elevated": "hover", "notification": "secondary",
        "notification-error": "danger", "shadow": "bg", "misc": "fg_muted",
        "accent": "accent", "accent-active": "accent", "accent-inactive": "card",
        "banner": "accent", "border-active": "accent", "border-inactive": "panel",
        "header": "fg",
    }
    theme = root / "Themes/marketplace"
    write(theme / "color.ini", "[Wallpaper]\n" + "\n".join(
        f"{key} = {palette[role].lstrip('#')}" for key, role in roles.items()) + "\n")
    stylesheet = theme / "user.css"
    start, end = "/* BEGIN GENESIS THEME TYPE */", "/* END GENESIS THEME TYPE */"
    raw = stylesheet.read_text() if stylesheet.is_file() else ""
    base = re.sub(re.escape(start) + r".*?" + re.escape(end) + r"\n?", "", raw, flags=re.S)
    choice, radius, width = current_app_style(cfg)
    frame = f"""
body, .encore-text {{
    font-family: "{desktop_font(cfg)[0]}", sans-serif !important;
    font-weight: {desktop_font(cfg)[1]};
}}
body :is(.Root__globalNav, .main-yourLibraryX-entryPoints, .Root__main-view,
         .main-nowPlayingBar-container, [data-testid="now-playing-bar"], .Root__right-sidebar) {{
    border-radius: {radius}px !important;
}}
body :is(.main-yourLibraryX-entryPoints, .Root__right-sidebar) {{
    position: relative;
}}
"""
    if choice == "sekai":
        panels = (
            ".Root__globalNav:hover:not(:has(.main-topBar-searchBar:focus))",
            ".main-yourLibraryX-entryPoints:hover",
            ".Root__nav-bar:hover .main-yourLibraryX-entryPoints",
            ".Root__main-view:hover",
            ':is(.main-nowPlayingBar-container, [data-testid="now-playing-bar"]):hover',
            ".Root__right-sidebar:hover",
        )
        hovered = ",\n".join(f"body {panel}" for panel in panels)
        overlays = ",\n".join(f"body {panel}::after" for panel in panels)
        labels = ",\n".join(f"body {panel}::before" for panel in panels)
        frame += f"""
{hovered} {{
    border-image: none !important;
    border-color: transparent !important;
}}
{overlays} {{
    content: "" !important;
    position: absolute !important;
    inset: 0 !important;
    z-index: 12 !important;
    pointer-events: none !important;
    border: solid var(--spice-accent) !important;
    border-width: {width}px {width * 2}px {width * 2}px {width}px !important;
    border-right-color: var(--spice-notification) !important;
    border-bottom-color: var(--spice-notification) !important;
    border-radius: inherit !important;
    background: transparent !important;
}}
{labels} {{
    z-index: 13 !important;
    background-color: var(--spice-main) !important;
    padding-inline: 4px !important;
}}
"""
    updated = base + (start + frame + end + "\n" if frame else "")
    if updated != raw:
        write(stylesheet, updated)
    binary = shutil.which("spicetify") or Path.home() / ".spicetify/spicetify"
    result = subprocess.run([str(binary), "refresh", "-n"], capture_output=True, text=True, timeout=20)
    if result.returncode:
        raise RuntimeError((result.stderr or result.stdout).strip())
    if node := shutil.which("node"):
        # Refresh the stylesheet through the launcher's local DevTools port
        # when Spotify is open. The saved palette also loads on next launch.
        subprocess.run([node, "--input-type=module", "-e", """
            try {
                const pages = await (await fetch("http://127.0.0.1:9333/json/list",
                    { signal: AbortSignal.timeout(500) })).json();
                const page = pages.find(p => p.type === "page" &&
                    p.url.startsWith("https://xpui.app.spotify.com/"));
                if (page) {
                    const socket = new WebSocket(page.webSocketDebuggerUrl);
                    socket.addEventListener("open", () => socket.send(JSON.stringify({
                        id: 1, method: "Runtime.evaluate", params: { expression:
                            "window.dispatchEvent(new Event('43pr-spotify-palette'))"
                        }
                    })));
                    socket.addEventListener("message", () => socket.close());
                    socket.addEventListener("error", () => socket.close());
                    setTimeout(() => socket.close(), 800).unref();
                }
            } catch { /* Spotify is closed or its local debugging port is disabled. */ }
        """], capture_output=True, timeout=3)


def obsidian(cfg, pal, write):
    pal = pure_black_surfaces(neutral_surfaces(pal))
    registry = cfg / "obsidian" / "obsidian.json"
    if not registry.is_file():
        return
    variables = {
        "background-primary": "bg", "background-primary-alt": "panel",
        "background-secondary": "panel", "background-secondary-alt": "card",
        "background-modifier-hover": "hover", "background-modifier-border": "border",
        "text-normal": "fg", "text-muted": "fg_dim", "text-faint": "fg_muted",
        "text-accent": "accent", "text-accent-hover": "secondary",
        "interactive-accent": "accent", "interactive-accent-hover": "secondary",
        "text-on-accent": "selection_fg", "text-selection": "highlight",
        "link-color": "accent", "link-external-color": "accent",
        "color-accent": "accent", "color-accent-1": "accent", "color-accent-2": "secondary",
        "color-base-00": "bg", "color-base-10": "panel", "color-base-20": "panel",
        "color-base-25": "card", "color-base-30": "border", "color-base-35": "hover",
        "color-base-40": "border", "color-base-50": "fg_muted",
        "color-base-60": "fg_dim", "color-base-70": "fg_dim", "color-base-100": "fg",
    }
    h, lightness, saturation = colorsys.rgb_to_hls(
        *(channel / 255 for channel in bytes.fromhex(pal["accent"].lstrip("#")))
    )
    values = {name: pal[role] for name, role in variables.items()}
    values.update({"accent-h": f"{h * 360:.2f}", "accent-s": f"{saturation:.2%}",
                   "accent-l": f"{lightness:.2%}"})
    rules = "\n".join(f"  --{name}: {value} !important;" for name, value in values.items())
    family, weight = desktop_font(cfg)
    rules += f"""
  --font-interface: "{family}", sans-serif !important;
  --font-text: "{family}", sans-serif !important;
  --font-monospace: "{family}", monospace !important;
  --font-normal: {weight} !important;"""
    css = f"body.theme-dark, body.theme-light {{\n{rules}\n}}\n"
    choice, radius, stroke = current_app_style(cfg)
    edge = stroke if choice in ("sekai", "terminal") else 1
    depth = edge * 2 if choice == "sekai" else edge
    if choice == "terminal":
        css += """body:is(.theme-dark, .theme-light) {
  --radius-s: 0px;
  --radius-m: 0px;
  --radius-l: 0px;
  --input-radius: 0px;
  --tab-radius: 0px;
}
body:is(.theme-dark, .theme-light) :is(.workspace-tab-header-inner-title, .view-header-title, .nav-folder-title-content) {
  font-family: var(--font-interface);
  letter-spacing: 0.025em;
}
body:is(.theme-dark, .theme-light) .markdown-rendered blockquote {
  border-inline-start: 2px solid var(--interactive-accent);
}
body:is(.theme-dark, .theme-light) :is(.menu, .modal, .prompt) {
  background: var(--background-secondary-alt) !important;
  border: 1px solid var(--background-modifier-border) !important;
}
body:is(.theme-dark, .theme-light) :is(.prompt-input, .modal-header, .view-header) {
  box-shadow: inset 0 -1px var(--background-modifier-border);
}
body:is(.theme-dark, .theme-light) :is(.nav-folder-title, .nav-file-title, .suggestion-item).is-selected,
body:is(.theme-dark, .theme-light) .nav-file-title.is-active {
  background-color: var(--text-selection) !important;
  box-shadow: inset 2px 0 var(--interactive-accent);
}
body:is(.theme-dark, .theme-light) :is(button, input, a, [tabindex]):focus-visible {
  outline: 1px solid var(--interactive-accent) !important;
  outline-offset: -1px;
}
"""
    panels = ":is(.workspace-tab-header-container, .workspace-tab-container)"
    rails = ":is(.workspace-ribbon, .workspace-sidedock-vault-profile, .status-bar)"
    frame = f"""
body:is(.theme-dark, .theme-light) {{
  --genesis-panel-surface: var(--background-secondary);
  --genesis-panel-radius: {radius}px;
  --genesis-panel-edge: {edge}px;
  --genesis-panel-depth: {depth}px;
  --genesis-panel-shadow: var(--interactive-accent);
}}
body:is(.theme-dark, .theme-light) .workspace::before {{
  content: none !important;
}}
body:is(.theme-dark, .theme-light):not(.is-mobile) .app-container {{
  box-sizing: border-box;
  padding: 6px;
}}
body:is(.theme-dark, .theme-light):not(.is-mobile) .status-bar {{
  right: 6px;
  bottom: 6px;
}}
body:is(.theme-dark, .theme-light) .workspace-tabs > .workspace-tab-header-container {{
  margin: 4px 4px 6px;
}}
body:is(.theme-dark, .theme-light) .mod-root .workspace-tab-header-container {{
  box-sizing: border-box;
  min-height: max(44px, var(--header-height, 44px));
  padding-inline: 6px;
  align-items: center;
  min-width: 0;
}}
body:is(.theme-dark, .theme-light) .mod-root .workspace-tabs .workspace-tab-header-container-inner {{
  box-sizing: border-box;
  min-height: 0;
  align-self: stretch;
  padding-block: 2px;
  align-items: center;
}}
body:is(.theme-dark, .theme-light) .mod-root .workspace-tab-header-container-inner > .workspace-tab-header {{
  box-sizing: border-box;
  align-self: stretch;
  height: auto;
  padding-block: 1px;
}}
body:is(.theme-dark, .theme-light).is-hidden-frameless:not(.is-fullscreen) .titlebar-button-container.mod-right {{
  margin-top: 6px;
  margin-right: 8px;
}}
body:is(.theme-dark, .theme-light) .workspace-tabs > .workspace-tab-container {{
  margin: 0 4px 4px;
  min-height: 0;
  min-width: 0;
  overflow: hidden;
}}
body:is(.theme-dark, .theme-light) {rails} {{
  border-radius: var(--genesis-panel-radius);
  box-shadow: inset 0 0 0 1px var(--background-modifier-border);
}}
body:is(.theme-dark, .theme-light) {rails}:hover {{
  box-shadow:
    inset calc(-1 * var(--genesis-panel-depth)) calc(-1 * var(--genesis-panel-depth)) var(--genesis-panel-shadow),
    inset var(--genesis-panel-edge) var(--genesis-panel-edge) var(--interactive-accent) !important;
}}
body:is(.theme-dark, .theme-light):not(.is-mobile) :is(
  .workspace-ribbon.mod-primary .sidebar-toggle-button, .sidebar-toggle-button.mod-left
) {{
  display: none !important;
}}
body:is(.theme-dark, .theme-light):not(.is-mobile) .workspace-ribbon.mod-primary {{
  align-self: stretch;
  height: auto;
  min-height: 0;
  overflow-y: auto;
  margin-block: 4px 2px !important;
  padding-block-start: 6px !important;
  border-inline-end: 0 !important;
  background: var(--genesis-panel-surface) !important;
  box-shadow: inset 0 0 0 1px var(--background-modifier-border) !important;
}}
body:is(.theme-dark, .theme-light):not(.is-mobile) .workspace-ribbon.mod-primary::before {{
  content: none !important;
}}
body:is(.theme-dark, .theme-light):not(.is-mobile) .workspace-ribbon.mod-primary:is(:hover, :focus-within) {{
  box-shadow: inset 0 0 0 1px var(--interactive-accent) !important;
}}
body:is(.theme-dark, .theme-light) :is(.workspace-ribbon .clickable-icon, .sidebar-toggle-button > .clickable-icon) {{
  border-radius: var(--genesis-panel-radius);
}}
body:is(.theme-dark, .theme-light) .workspace-tabs .workspace-tab-header {{
  background: transparent !important;
  border-color: transparent !important;
  box-shadow: none !important;
  outline: none;
}}
body:is(.theme-dark, .theme-light) .workspace-tabs .workspace-tab-header-inner {{
  background: transparent !important;
  box-shadow: none !important;
}}
body:is(.theme-dark, .theme-light) .workspace-tabs .workspace-tab-header.is-active .workspace-tab-header-inner {{
  background-color: var(--background-modifier-hover) !important;
}}
body:is(.theme-dark, .theme-light) .workspace-ribbon .clickable-icon:is(:hover, :focus-visible):not(.sidebar-toggle-button *),
body:is(.theme-dark, .theme-light) .workspace-tabs .workspace-tab-header:is(:hover, :focus-visible) .workspace-tab-header-inner {{
  border-radius: var(--genesis-panel-radius);
  box-shadow: inset 0 0 0 1px var(--interactive-accent) !important;
}}
body:is(.theme-dark, .theme-light) {panels} {{
  position: relative;
  border-radius: var(--genesis-panel-radius) !important;
  background-color: var(--genesis-panel-surface) !important;
  box-shadow: inset 0 0 0 1px var(--background-modifier-border);
}}
/* Paint the editor surface once, on the tab container. */
body:is(.theme-dark, .theme-light) .mod-root .workspace-tab-container :is(
  .workspace-leaf-content, .view-content, .markdown-source-view, .markdown-preview-view
),
body:is(.theme-dark, .theme-light) .mod-root .workspace-tab-container .workspace-leaf-content > .view-header {{
  background-color: transparent !important;
}}
body:is(.theme-dark, .theme-light) .workspace-tab-header-container:is(:hover, :focus-within) {{
  box-shadow:
    inset calc(-1 * var(--genesis-panel-depth)) calc(-1 * var(--genesis-panel-depth)) var(--genesis-panel-shadow),
    inset var(--genesis-panel-edge) var(--genesis-panel-edge) var(--interactive-accent) !important;
}}
body:is(.theme-dark, .theme-light) .workspace-tab-container:hover::after {{
  content: "";
  position: absolute;
  inset: 0;
  z-index: 2;
  pointer-events: none;
  box-sizing: border-box;
  background: transparent;
  border: solid var(--interactive-accent);
  border-width: var(--genesis-panel-edge) var(--genesis-panel-depth)
    var(--genesis-panel-depth) var(--genesis-panel-edge);
  border-right-color: var(--genesis-panel-shadow);
  border-bottom-color: var(--genesis-panel-shadow);
  border-radius: inherit;
}}
body:is(.theme-dark, .theme-light) .mod-left-split .workspace-tab-container:hover {{
  outline: max(1px, var(--genesis-panel-edge)) solid var(--interactive-accent) !important;
  outline-offset: -2px;
}}
body:is(.theme-dark, .theme-light) .mod-left-split .workspace-tab-container:hover::after {{
  content: none;
}}
body:is(.theme-dark, .theme-light) :is(.workspace-tab-header, .modal, .prompt, .menu, .empty-state-action) {{
  border-radius: var(--genesis-panel-radius) !important;
}}
body:is(.theme-dark, .theme-light) .empty-state-action:hover {{
  background-color: var(--background-modifier-hover);
  color: var(--text-accent);
}}
"""
    if choice == "terminal":
        frame += """
body:is(.theme-dark, .theme-light) .workspace-tabs .workspace-tab-header.is-active .workspace-tab-header-inner {
  box-shadow: inset 0 -2px var(--interactive-accent) !important;
}
"""
    if choice == "sekai":
        surfaces = (
            ":is(.workspace-tab-header-container, .workspace-tab-container, "
            ".workspace-ribbon.mod-primary, .workspace-sidedock-vault-profile, .status-bar, "
            ".modal, .prompt, .menu)"
        )
        frame += f"""
body:is(.theme-dark, .theme-light):not(.is-mobile) {surfaces} {{
  --genesis-frame-line: color-mix(in srgb, var(--interactive-accent) 60%, var(--genesis-panel-surface));
  background-color: var(--genesis-panel-surface) !important;
  border-color: transparent !important;
  box-shadow: inset 0 0 0 {edge}px var(--genesis-frame-line),
              inset -{depth}px 0 var(--genesis-frame-line),
              inset 0 -{depth}px var(--genesis-frame-line) !important;
  outline: none !important;
}}
body:is(.theme-dark, .theme-light):not(.is-mobile) {surfaces}:is(:hover, :focus-within) {{
  --genesis-frame-line: color-mix(in srgb, var(--interactive-accent) 62%, white);
  box-shadow: inset 0 0 0 {edge}px var(--genesis-frame-line),
              inset -{depth}px 0 var(--genesis-frame-line),
              inset 0 -{depth}px var(--genesis-frame-line) !important;
  outline: none !important;
}}
body:is(.theme-dark, .theme-light) .workspace-tab-container:hover::after {{
  content: none !important;
}}
"""
    snippets = {"genesis-matugen": css, "genesis-panel-style": frame}
    for vault in json.loads(registry.read_text()).get("vaults", {}).values():
        if not vault.get("path"):
            continue
        directory = Path(vault["path"]) / ".obsidian"
        if not directory.is_dir():
            continue
        appearance = directory / "appearance.json"
        settings = json.loads(appearance.read_text()) if appearance.is_file() else {}
        enabled = list(settings.get("enabledCssSnippets") or [])
        changed = False
        for name, stylesheet in snippets.items():
            target = directory / "snippets" / f"{name}.css"
            if not target.exists():
                write(target, stylesheet)
                if name not in enabled:
                    enabled.append(name)
                    changed = True
            elif target.read_text() != stylesheet:
                # Keep the inode so an open vault's file watcher sees the edit.
                target.write_text(stylesheet)
        if changed:
            settings["enabledCssSnippets"] = enabled
            write(appearance, json.dumps(settings, indent=2) + "\n")


def dolphin(cfg, pal, write):
    config = cfg / "dolphinrc"
    if not config.is_file() and not shutil.which("dolphin"):
        return
    data = Path(os.environ.get("XDG_DATA_HOME", Path.home() / ".local/share"))
    path = data / "color-schemes" / "GenesisMatugen.colors"
    sections = ["[General]\nName=Genesis Matugen", "[KDE]\ncontrast=4"]
    for group, bg, alternate, fg in (
        ("Window", "panel", "card", "fg"), ("View", "bg", "panel", "fg"),
        ("Button", "card", "panel", "fg"), ("Header", "panel", "card", "fg"),
        ("Complementary", "panel", "card", "fg"), ("Tooltip", "card", "panel", "fg"),
        ("Selection", "selection_bg", "selection_bg", "selection_fg"),
    ):
        roles = {
            "BackgroundNormal": bg, "BackgroundAlternate": alternate, "ForegroundNormal": fg,
            "ForegroundInactive": "fg_dim", "ForegroundActive": "accent",
            "ForegroundLink": "accent", "ForegroundVisited": "secondary",
            "ForegroundNegative": "danger", "ForegroundNeutral": "secondary",
            "ForegroundPositive": "ok", "DecorationFocus": "accent", "DecorationHover": "secondary",
        }
        values = []
        for key, role in roles.items():
            color = pal[role].lstrip("#")
            rgb = ",".join(str(int(color[index:index + 2], 16)) for index in (0, 2, 4))
            values.append(f"{key}={rgb}")
        sections.append(f"[Colors:{group}]\n" + "\n".join(values))
    write(path, "\n\n".join(sections) + "\n")
    if shutil.which("kwriteconfig6"):
        subprocess.run(["kwriteconfig6", "--file", str(config), "--group", "UiSettings",
                        "--key", "ColorScheme", path.stem], check=True, timeout=3)
    if shutil.which("busctl") and os.environ.get("DBUS_SESSION_BUS_ADDRESS"):
        subprocess.run(["busctl", "--user", "emit", "/KGlobalSettings", "org.kde.KGlobalSettings",
                        "notifyChange", "ii", "0", "0"], check=True, timeout=3)


def apply_app_themes(cfg, pal, write, warn, light, include_editor=True):
    palette = {
        "bg": pal["app_bg"], "panel": pal["app_panel"], "card": pal["app_card"],
        "fg": pal["qs_text"], "fg_dim": pal["qs_text_dim"], "fg_muted": pal["fg_muted"],
        "accent": pal["qs_accent"], "secondary": pal["qs_accent2"],
        "hover": pal["bg_hover"], "highlight": pal["highlight"], "danger": pal["danger"],
        "ui": "vs" if light else "vs-dark",
        "border": pal["border"], "ok": pal["qs_ok"],
        "selection_bg": pal["selection_bg"], "selection_fg": pal["selection_fg"],
    }
    integrations = (vscode, obsidian, dolphin, discord, spotify) if include_editor else (obsidian, discord, spotify)
    for integration in integrations:
        try:
            if integration is discord:
                integration(cfg, palette)
            else:
                integration(cfg, palette, write)
        except (OSError, ValueError, RuntimeError, subprocess.SubprocessError) as error:
            warn(f"{integration.__name__} theme: {error}")
