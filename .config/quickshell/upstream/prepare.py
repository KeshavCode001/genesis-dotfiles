"""Connect the installed upstream components to Genesis settings."""
import re
import sys
from pathlib import Path


def replace(text, original, replacement):
    if replacement in text:
        return text
    if original not in text:
        raise ValueError(f"Upstream QML changed around {original.splitlines()[0]!r}")
    return text.replace(original, replacement, 1)


def write(path, text):
    if not path.exists() or path.read_text() != text:
        path.write_text(text)


def sync_typography(asura, serpantinum):
    settings_dir = Path(__file__).resolve().parent
    write(asura / "Asura/GenesisTypography.qml", (settings_dir / "GenesisTypography.qml").read_text())
    registry = asura / "Asura/qmldir"
    entry = "singleton GenesisTypography 1.0 GenesisTypography.qml"
    source = registry.read_text()
    if entry not in source.splitlines():
        write(registry, source.rstrip() + "\n" + entry + "\n")

    for component in (asura / "Modules").rglob("*.qml"):
        source = component.read_text()
        themed = re.sub(
            r'font.family:\s*"(?:Monocraft|Google Sans[^"]*|GeistMono Nerd Font Propo|JetBrains(?:Mono Nerd Font Propo| Mono)|monospace|sans-serif)"',
            "font.family: GenesisText.GenesisTypography.family; font.styleName: GenesisText.GenesisTypography.styleName",
            source)
        if component.is_relative_to(asura / "Modules/Bar/Menus"):
            themed = re.sub(r'(?m)^( +)family: "(?:GeistMono Nerd Font Propo|Google Sans|Monocraft)"',
                            r'\1family: GenesisText.GenesisTypography.family; styleName: GenesisText.GenesisTypography.styleName', themed)
            # Bind implicit text defaults too, leaving symbol glyphs alone.
            def bind_label(match):
                block = match[0]
                if re.search(r'\b(?:family|font|styleName)\s*:|[\ue000-\uf8ff\U000f0000-\U0010ffff]', block):
                    return block
                return block.replace('{', '{\n' + match[1] + '    font.family: GenesisText.GenesisTypography.family; font.styleName: GenesisText.GenesisTypography.styleName', 1)
            themed = re.sub(r'(?ms)^( +)(?:contentItem: )?Text(?:Input|Field|Edit|Area)? \{\n.*?^\1\}', bind_label, themed)
        if component.is_relative_to(asura / "Modules/Bar/Menus") or component.name == "AppLauncher.qml":
            # Keep the launcher's text metrics and its animated letters in sync.
            themed = re.sub(
                r'(?m)^( +)(font\.)?family: (GenesisText\.GenesisTypography\.family|root\.genesisFontFamily)(.*)$(?!\n +(?:font\.)?letterSpacing:)',
                r'\g<0>\n\1\2letterSpacing: \3 === "Roboto Serif" ? -0.55 : 0', themed)
        if themed != source:
            namespace = "import qs.Asura as GenesisText\n"
            if namespace not in themed:
                themed = themed.replace("import QtQuick\n", "import QtQuick\n" + namespace, 1)
            if namespace in themed:
                write(component, themed)

    # The launcher paints its own caret at the animated character positions.
    launcher = asura / "Modules/Launcher/AppLauncher.qml"
    source = launcher.read_text()
    if "cursorDelegate: Item" not in source:
        write(launcher, source.replace("cursorVisible: false", "cursorVisible: false\n                            cursorDelegate: Item { visible: false }", 1))

    backend = serpantinum / "singletons/theme/ThemeBackend.qml"
    source = backend.read_text()
    source = replace(source, '    property string fontFamily: "Adwaita Mono"',
                     '    property string fontFamily: "Adwaita Mono"\n'
                     '    property string genesisFontStyle: ""')
    source = replace(source, '        if (themeConfig.fontFamily !== undefined) {',
                     '        root.genesisFontStyle = Number(themeConfig.genesisFontWeight ?? 400) >= 700 ? "Bold" : "";\n'
                     '        if (themeConfig.fontFamily !== undefined) {')
    write(backend, source)
    for component in (serpantinum / "quickactions").rglob("*.qml"):
        source = component.read_text()
        themed = source.replace('font.family: "Monocraft"', "font.family: ThemeBackend.fontFamily")
        themed = themed.replace('? "Monocraft" : ThemeBackend.iconFont',
                                '? ThemeBackend.fontFamily : ThemeBackend.iconFont')
        themed = re.sub(r'(font\.family: ThemeBackend\.fontFamily)(?!; font\.styleName|[\w.])',
                        r'\1; font.styleName: ThemeBackend.genesisFontStyle', themed)
        themed = re.sub(
            r'(?m)^( +)(font.family: genesisConsoleHeader.terminal \? ThemeBackend.fontFamily : ThemeBackend.iconFont)$(?!\n +font.styleName:)',
            r'\1\2\n\1font.styleName: genesisConsoleHeader.terminal ? ThemeBackend.genesisFontStyle : ""', themed)
        themed = re.sub(
            r'(?m)^( +)(font.family: genesisConsoleHeader.terminal \? ThemeBackend.fontFamily : ThemeBackend.iconFont)$(?!\n +font.styleName:)',
            r'\1\2\n\1font.styleName: genesisConsoleHeader.terminal ? ThemeBackend.genesisFontStyle : ""', themed)
        write(component, themed)


asura, serpantinum = map(Path, sys.argv[1:3])
if sys.argv[3:] == ["--typography-only"]:
    sync_typography(asura, serpantinum)
    raise SystemExit(0)

# Genesis restores the session wallpaper and owns the wallpaper picker.
config_qml = asura / "Asura/Config.qml"
config_source = config_qml.read_text()
config_source = re.sub(
    r"(?m)^                wallpaperService\.applyWallpaper\(\);\n", "", config_source, count=1)
config_source = re.sub(
    r"\n                    Qt\.callLater\(function\(\) \{\n"
    r"                        wallpaperService\.applyWallpaper\(\);\n"
    r"                    \}\);", "", config_source, count=1)
write(config_qml, config_source)

notification_qml = asura / "Services/NotificationService.qml"
notification_source = notification_qml.read_text()
notification_source = re.sub(
    r'(?ms)^    property var notifications: \[\s*\{[^{}]*'
    r'summary: "Welcome to Shell"[^{}]*\}\s*\]',
    "    property var notifications: []", notification_source, count=1)
write(notification_qml, notification_source)

modules = asura / "Modules"
picker = (modules / "WallpaperSelector.qml").read_text()
picker = replace(picker, '    property string appliedWallpaperUrl: ""', '''    property string appliedWallpaperUrl: ""
    property real fillOpacity: -1
    property bool genesisTerminal: false
    property url genesisFolder
    property string genesisActiveWallpaper
    signal genesisWallpaperSelected(url wallpaper)''')
picker = replace(picker, 'folder: "file://" + String(Quickshell.env("HOME")) + Config.cfg.wallpaperFolder',
                 "folder: root.genesisFolder")
picker = replace(picker,
                 "!imageFolderModel || imageFolderModel.count === 0 || !Config.cfg || !Config.cfg.wallpaper",
                 "!imageFolderModel || imageFolderModel.count === 0 || !root.genesisActiveWallpaper")
picker = replace(picker, 'var target = Config.cfg.wallpaper.toString().replace(/^file:\\/\\//, "").trim();',
                 "var target = root.genesisActiveWallpaper;")
start = picker.index("            try {\n                Config.cfg.wallpaper = cleanPath;")
end = picker.index("\n        }", start)
picker = picker[:start] + "            root.genesisWallpaperSelected(url);" + picker[end:]
picker = replace(picker, "color: Qt.alpha(surfaceContainer, 0.4)",
                 "color: Qt.alpha(surfaceContainer, root.fillOpacity < 0 ? 0.4 : root.fillOpacity)")
picker = picker.replace('color: "white"', 'color: Colors.cfg.text')
picker = picker.replace('? "white" : "#a6adc8"', '? Colors.cfg.text : Colors.cfg.textSecondary')
picker = picker.replace('Colors.cfg.warning || "#F5A97F"', 'Colors.cfg.secondary')
picker = picker.replace('searchQuery + ".svg"]',
    'searchQuery + ".svg", ...["gif", "mp4", "mkv", "webm", "mov"].map(ext => searchQuery + "." + ext)]')
picker = picker.replace('        showDirs: false', '        showDirs: false\n        caseSensitive: false', 1)
picker = picker.replace("import Quickshell\n", "import Quickshell\nimport Quickshell.Io\n", 1)
picker = picker.replace("    signal genesisWallpaperSelected(url wallpaper)", """    signal genesisWallpaperSelected(url wallpaper)
    property var videoThumbnails: ({})

    Process {
        running: root.visible && String(root.genesisFolder) !== ""
        command: ["python3",
            (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config")
                + "/quickshell/hyprquickpaper/video-thumbnail.py",
            "--folder", String(root.genesisFolder)]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim())
                    root.videoThumbnails = JSON.parse(text);
            }
        }
    }""", 1)
picker = picker.replace("            property string imageUrl: fileUrl", r"""            property string imageUrl: fileUrl
            readonly property bool videoWallpaper: /\.(mp4|mkv|webm|mov)$/i.test(fileName)
            readonly property string videoThumbnail: root.videoThumbnails[fileName] || "" """.rstrip(), 1)
picker = picker.replace("                    source: fileUrl",
    "                    source: delegateRoot.videoWallpaper ? delegateRoot.videoThumbnail : fileUrl", 1)
picker = picker.replace("                OpacityMask {",
    """                Text {
                    anchors.centerIn: parent
                    visible: delegateRoot.videoWallpaper && originalImage.status !== Image.Ready
                    text: "▶"
                    color: Colors.cfg.primary
                    font.pixelSize: 36
                }

                OpacityMask {""", 1)
picker = re.sub(r'(?m)^( +radius: )(\d+)$', r'\1root.genesisTerminal ? 0 : \2', picker)
picker = picker.replace('text: qsTr("Search wallpapers...")',
                        'text: root.genesisTerminal ? "> find wallpaper..." : qsTr("Search wallpapers...")')
picker = picker.replace('border.color: "light gray"', 'border.color: root.genesisTerminal ? root.primary : "light gray"')
picker = picker.replace('text: fileName', 'text: root.genesisTerminal ? "[ " + fileName + " ]" : fileName')
picker = picker.replace('return [searchQuery + ".png"',
    'if (root.genesisTerminal) return ["png", "jpg", "jpeg", "webp"].map(ext => searchQuery + "." + ext);\n            return [searchQuery + ".png"')
picker = picker.replace('result.push(base);', 'if (!root.genesisTerminal || /[.](png|jpe?g|webp)$/i.test(base)) result.push(base);')
write(modules / "GenesisWallpaperSelector.qml", picker)

control_dir = modules / "Bar/Menus/ControlPanel"
def terminal_corners(source):
    source = replace(source, "    id: root", "    id: root\n    property bool genesisTerminal: false")
    return re.sub(r"(?m)^( +radius: )(?!root\.genesisTerminal)([^\n]+)$",
                  r"\1root.genesisTerminal ? 0 : (\2)", source)


dashboard = control_dir / "DashboardTab.qml"
dashboard_text = dashboard.read_text().replace("        nightLightProc.running = false;\n", "")
dashboard_text = re.sub(r"    function toggleNightLight\(\) \{.*?\n    \}\n\n", "", dashboard_text, count=1, flags=re.S)
dashboard_text = dashboard_text.replace('    Process {\n        id: nightLightProc\n\n        command: []\n    }\n\n', "")
dashboard_text = replace(dashboard_text, '    property bool nightLightActive: false',
    '    property bool nightLightActive: false\n    signal genesisSettings(string page)')
dashboard_text = replace(dashboard_text, '    signal genesisSettings(string page)',
    '    signal genesisSettings(string page)\n    signal genesisToggleNightLight()')
for page, action in [
    ("display", "root.genesisToggleNightLight()"),
    ("wifi", "WifiService.toggleWifi()"),
    ("bluetooth", "BluetoothService.togglePower()"),
    ("volume", "AudioService.toggleMicMute()"),
]:
    context = f'root.genesisSettings("{page}")'
    patched = f'onClicked: {action}\n                    onContextRequested: {context}'
    current = f'onClicked: {context}'
    if current not in dashboard_text:
        current = "onClicked: " + ("root.toggleNightLight()" if page == "display" else action)
    dashboard_text = replace(dashboard_text, current, patched)
dashboard_text = re.sub(r"(?m)^( +)DashboardQuickToggle \{\n(?! +genesisTerminal:)",
                        r"\1DashboardQuickToggle {\n\1    genesisTerminal: root.genesisTerminal\n", dashboard_text)
if "id: genesisAlbumPanel" not in dashboard_text:
    start = dashboard_text.index("            Item {\n                id: playerContainer")
    end = dashboard_text.index("            ColumnLayout {\n                Layout.fillWidth: true\n                spacing: 2", start)
    dashboard_text = dashboard_text[:start] + """            ColumnLayout {
                id: genesisAlbumPanel

                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 210
                spacing: 5

                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: width
                    radius: 0
                    clip: true
                    color: Colors.cfg.surfaceContainerLowest

                    Image {
                        id: albumCover
                        anchors.fill: parent
                        source: root.artUrl
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                    }

                    Text {
                        anchors.centerIn: parent
                        visible: albumCover.status !== Image.Ready
                        text: "music_note"
                        color: root.color1
                        font.pixelSize: 32
                        font.family: "Material Symbols Rounded"
                    }
                }

                Slider {
                    id: trackProgress
                    Layout.fillWidth: true
                    Layout.preferredHeight: 20
                    from: 0
                    to: Math.max(1, root.player?.length ?? 0)
                    value: Math.max(0, Math.min(to, root.player?.position ?? 0))
                    enabled: (root.player?.length ?? 0) > 0 && root.player?.canSeek !== false
                    Accessible.name: "Playback position"
                    leftPadding: 0
                    rightPadding: 0
                    onMoved: {
                        if (!root.player || !enabled) return;
                        root.player.position = value;
                        root.player.positionChanged();
                    }
                    background: Rectangle {
                        x: trackProgress.leftPadding
                        y: (trackProgress.height - height) / 2
                        width: trackProgress.availableWidth
                        height: 4
                        color: Qt.alpha(root.textColor, 0.22)
                        Rectangle {
                            width: parent.width * trackProgress.visualPosition
                            height: parent.height
                            color: root.color1
                        }
                    }
                    handle: Rectangle {
                        x: trackProgress.leftPadding + trackProgress.visualPosition * (trackProgress.availableWidth - width)
                        y: (trackProgress.height - height) / 2
                        width: 8
                        height: 8
                        color: root.color1
                        visible: trackProgress.enabled
                        border.width: trackProgress.activeFocus ? 1 : 0
                        border.color: root.textBright
                    }
                }
            }

""" + dashboard_text[end:]
def overview_surfaces(source):
    source = re.sub(r"(?m)^    property (?:bool genesisTerminal|bool genesisMinimal|real genesisOpacity): [^\n]+\n", "", source)
    source = re.sub(r"(?ms)^    function genesisFill[^\n]* \{.*?^    \}\n", "", source)
    source = terminal_corners(source)
    source = replace(source, "    property bool genesisTerminal: false", """    property bool genesisTerminal: false
    property bool genesisMinimal: false
    property real genesisOpacity: -1
    function genesisFill(fill: color): color {
        if (genesisOpacity < 0) return fill;
        // Preserve the relative strength of tints, such as a 4% text-color wash.
        return Qt.alpha(fill, fill.a * genesisOpacity);
    }""")
    # Radius and color pairs belong to shape backgrounds, so text stays crisp.
    source = re.sub(r"(?m)^( +radius: root\.genesisTerminal \? 0 : )(?!root\.genesisMinimal)([^\n]+)$",
                    r"\1root.genesisMinimal ? Math.min(8, width / 2, height / 2) : \2", source)
    source = re.sub(r"(?m)^( +radius: root\.genesisTerminal[^\n]*\n +color: )(?!root\.genesisFill|root\.genesisOpacity|\{)([^\n]+)$",
                    r"\1root.genesisFill(\2)", source)
    # These card surfaces already have upstream alpha. Apply the bar alpha once.
    source = source.replace("root.genesisFill(root.surface)",
                            "root.genesisOpacity >= 0 ? root.genesisFill(Colors.cfg.surface) : root.surface")
    return re.sub(
        r"(?m)^([ \t]*color: root\.genesisFill\()(.+)\)$",
        lambda m: m[1] + m[2].replace("Qt.alpha(root.textColor,",
            "Qt.alpha(root.genesisOpacity >= 0 ? Colors.cfg.surfaceContainer : root.textColor,") + ")",
        source,
    )


dashboard_text = replace(dashboard_text, "                id: genesisAlbumPanel",
    "                id: genesisAlbumPanel\n                visible: !root.genesisMinimal")
# Rebuild this generated block once, including when upgrading a patched shell.
dashboard_text = re.sub(r"(?ms)^ {12}GenesisVinyl \{\n.*?^ {12}\}\n", "", dashboard_text)
dashboard_text = replace(dashboard_text, "            ColumnLayout {\n                id: genesisAlbumPanel", """            GenesisVinyl {
                visible: root.genesisMinimal
                Layout.alignment: Qt.AlignHCenter
                Layout.preferredWidth: 230
                Layout.preferredHeight: 230
                artwork: root.artUrl
                playing: root.isPlaying
                player: root.player
                accent: root.color1
                surface: root.genesisFill(Colors.cfg.surfaceContainerLowest)
                labelSurface: root.genesisFill(root.surfaceContainer)
                foreground: root.textBright
            }
            ColumnLayout {
                id: genesisAlbumPanel""")
dashboard_text = replace(dashboard_text, 'import qs.Services', 'import qs.Services\nimport "../../../.."')
dashboard_text = re.sub(r"(?m)^( +genesisTerminal: root\.genesisTerminal\n)(?! +genesisMinimal:)",
                        r"\1                    genesisMinimal: root.genesisMinimal\n                    genesisOpacity: root.genesisOpacity\n", dashboard_text)
write(dashboard, overview_surfaces(dashboard_text))

toggle = control_dir / "DashboardQuickToggle.qml"
toggle_text = replace(toggle.read_text(), '    signal clicked()',
    '    signal clicked()\n    signal contextRequested()')
toggle_text = replace(toggle_text, '            hoverEnabled: true',
    '            hoverEnabled: true\n            acceptedButtons: Qt.LeftButton | Qt.RightButton')
write(toggle, overview_surfaces(replace(toggle_text, '            onClicked: {',
    '            onClicked: mouse => {\n                if (mouse.button === Qt.RightButton) {\n'
    '                    root.contextRequested();\n                    return;\n                }')))

control = control_dir / "ControlPanel.qml"
control_text = re.sub(
    r"^ +(?:signal genesisSettings\(string page\)|signal genesisToggleNightLight\(\)|"
    r"genesisMinimal: root.genesisMinimal|genesisOpacity: root.genesisOpacity|"
    r"property bool genesisNightLight: false|nightLightActive: root.genesisNightLight|genesisTerminal: root.genesisTerminal|"
    r"onGenesisSettings: page => root.genesisSettings\(page\)|"
    r"onGenesisToggleNightLight: root.genesisToggleNightLight\(\))\n",
    "", control.read_text(), flags=re.M)
control_text = replace(control_text, '    signal hideMenu()',
    '    signal hideMenu()\n    signal genesisSettings(string page)\n'
    '    signal genesisToggleNightLight()\n    property bool genesisNightLight: false')
write(control, overview_surfaces(replace(control_text, '                DashboardTab {',
    '                DashboardTab {\n                    genesisTerminal: root.genesisTerminal\n'
    '                    genesisMinimal: root.genesisMinimal\n'
    '                    genesisOpacity: root.genesisOpacity\n'
    '                    nightLightActive: root.genesisNightLight\n'
    '                    onGenesisSettings: page => root.genesisSettings(page)\n'
    '                    onGenesisToggleNightLight: root.genesisToggleNightLight()')))

app_launcher = modules / "Launcher/AppLauncher.qml"
launcher_source = app_launcher.read_text()
launcher_source = replace(launcher_source, "    property bool isOpen: false", """    property bool isOpen: false
    property bool genesisFixedRows: false
    property bool genesisIcons: true
    property bool genesisOpacityPicker: false

    function genesisSetOpacity(query) {
        const match = query.trim().match(/^([2-9]|10|[2-9][0-9]|100)%?$/);
        if (!match) return false;
        let value = Number(match[1]);
        if (value <= 10) value *= 10;
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/opacity.sh", String(value)]);
        hideLauncher();
        return true;
    }""")
launcher_source = replace(launcher_source, "        var q = searchQuery.trim();\n        if (isShellMode)", """        var q = searchQuery.trim();
        if (genesisOpacityPicker) {
            return [100, 90, 80, 70, 60, 50, 40, 30, 20].filter(value => {
                return !q || String(value).startsWith(q.replace(/%$/, ""));
            }).map(value => ({
                name: value + "%", id: "opacity-" + value, icon: "", customIcon: true, isCommand: true,
                execute: () => root.genesisSetOpacity(String(value))
            }));
        }
        if (isShellMode)""")
launcher_source = launcher_source.replace("Math.min(filteredApps.length, maxVisible) * itemH",
    "(genesisFixedRows ? maxVisible : Math.min(filteredApps.length, maxVisible)) * itemH")
launcher_source = launcher_source.replace("Math.min(root.filteredApps.length, root.maxVisible) * root.itemH",
    "(root.genesisFixedRows ? root.maxVisible : Math.min(root.filteredApps.length, root.maxVisible)) * root.itemH")
launcher_source = replace(launcher_source, 'root.isSearching ? "" : "Search apps…"',
    'root.isSearching ? "" : (root.genesisOpacityPicker ? "Window opacity · Type 2–10" : "Search apps…")')
launcher_source = replace(launcher_source, "                                    if (root.gridMode) {\n                                        if (root.allApps.length",
    "                                    if (root.genesisOpacityPicker && root.genesisSetOpacity(root.searchQuery)) {\n"
    "                                        event.accepted = true;\n                                        return;\n"
    "                                    }\n                                    if (root.gridMode) {\n                                        if (root.allApps.length")
launcher_source = replace(launcher_source, "                                width: Math.round(36 * uiScale)\n                                height:",
    "                                visible: root.genesisIcons\n                                width: Math.round(36 * uiScale)\n                                height:")
launcher_source = replace(launcher_source, "                                    id: tileAppIcon",
    "                                    id: tileAppIcon\n                                    visible: root.genesisIcons")
launcher_source = replace(launcher_source, "                        id: gridToggleBtn",
    "                        id: gridToggleBtn\n                        enabled: !root.genesisOpacityPicker")
launcher_source = launcher_source.replace(
    "event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)",
    "!root.genesisOpacityPicker && event.key === Qt.Key_A && (event.modifiers & Qt.ControlModifier)")
launcher_source = replace(launcher_source, "    property real uiScale: 1.1",
    '    property real uiScale: 1.1\n    property string genesisFontFamily: "Roboto Serif"\n    property int genesisFontWeight: Font.Bold')
launcher_source = re.sub(r'(?m)(family: )"(?:Google Sans|Monocraft)"',
                         r"\1root.genesisFontFamily", launcher_source)
launcher_source = re.sub(r'(?m)^( +)(font\.)?family: root\.genesisFontFamily$',
                         r"\g<0>\n\1\2weight: root.genesisFontWeight", launcher_source)
launcher_source = re.sub(
    r'(?m)^ +(?:font\.)?weight: root\.genesisFontWeight\n(?=(?: *font\.pixelSize:[^\n]*\n)? *(?:font\.)?(?:weight|bold):)',
    "", launcher_source)
write(app_launcher, launcher_source)

notifications = modules / "Bar/Menus/ControlPanel/NotificationsTab.qml"
write(notifications, replace(notifications.read_text(),
    "scale: dismissing ? 0.95 : (cardH.hovered ? 1.01 : 1.0)",
    "scale: dismissing ? 0.95 : 1.0"))

scaler = serpantinum / "singletons/theme/Scaler.qml"
write(scaler, replace(scaler.read_text(), "return val;", "return val * root.uiScale;"))

theme = serpantinum / "singletons/theme/ThemeBackend.qml"
write(theme, replace(theme.read_text(), "    function applyColorObject(c) {\n        if (!c) return;",
                     '''    property var genesisPalette: null
    onGenesisPaletteChanged: applyColorObject(genesisPalette)

    function applyColorObject(c) {
        c = root.genesisPalette || c;
        if (!c) return;'''))

floating = serpantinum / "quickactions/Floating.qml"
source = floating.read_text()
surface_tint = '''kind: "quickactions"
                readonly property var genesisFrame: Config.rawSettings.theme?.genesisSekai ?? null
                color: Qt.alpha(Config.rawSettings.theme?.genesisTerminal ? "#080808" : Qt.tint(ThemeBackend.base,
                                Qt.alpha(ThemeBackend.primary, Config.rawSettings.theme?.genesisTint ?? 0.15)),
                                ThemeBackend.elementOpacity)
                blur: false'''
installed_tint = '''kind: "quickactions"
                color: Qt.alpha(Qt.tint(ThemeBackend.base, Qt.alpha(ThemeBackend.primary, 0.15)),
                                ThemeBackend.elementOpacity)
                blur: false'''
if surface_tint not in source:
    previous_tint = surface_tint.replace('Config.rawSettings.theme?.genesisTerminal ? "#080808" : ', "")
    if previous_tint in source:
        existing = previous_tint
    elif installed_tint in source:
        existing = installed_tint
    elif 'kind: "quickactions"\n                blur: false' in source:
        existing = 'kind: "quickactions"\n                blur: false'
    else:
        existing = 'kind: "quickactions"'
    source = replace(source, existing, surface_tint)
# Normalize the generated frame before reapplying it, including older rounded variants.
source = re.sub(r'(?ms)^            GenesisKeycap \{\n'
                r'                readonly property var card: sidebarSurface\.rects\[0\].*?'
                r'^            \}\n\n', "", source)
if 'id: genesisSidebarOutline' not in source:
    source = replace(source, '                    Rectangle {\n                        id: morphingBackground',
    '''                    Shape {
                        id: genesisSidebarOutline
                        anchors.fill: parent
                        z: 100
                        readonly property var style: sidebarSurface.genesisFrame
                        readonly property real thin: style?.stroke ?? 2
                        readonly property real thick: Math.max(thin, Math.min(thin + 2, style?.shadow ?? 5))
                        visible: !!style && thin > 0 && width > thick && height > thick * 2
                        preferredRendererType: Shape.CurveRenderer

                        // Draw in the rotating panel's coordinates. Both shoulders
                        // end at the screen edge, leaving the attached side open.
                        function contour(top, end, bottom) {
                            const f = sidebarSurface.filletRadius
                            const w = width - end, h = height - bottom
                            const r = Math.max(0, Math.min(floatingWidget.containerRadius - end, w - f, (h - top)/2))
                            return `M 0 ${-f} Q 0 ${top} ${f} ${top}
                                H ${w-r} Q ${w} ${top} ${w} ${top+r}
                                V ${h-r} Q ${w} ${h} ${w-r} ${h}
                                H ${f} Q 0 ${h} 0 ${height+f} Z`
                        }
                        ShapePath {
                            fillColor: Qt.alpha(ThemeBackend.primary, 1)
                            fillRule: ShapePath.OddEvenFill
                            strokeWidth: -1
                            PathSvg {
                                path: {
                                    const o = genesisSidebarOutline
                                    if (!o.visible) return ""
                                    const edge = floatingWidget.activeEdge
                                    return o.contour(0, 0, 0) + o.contour(
                                        edge === "right" || edge === "top" ? o.thick : o.thin,
                                        edge === "left" || edge === "top" ? o.thick : o.thin,
                                        edge === "left" || edge === "bottom" ? o.thick : o.thin)
                                }
                            }
                        }
                    }

                    Rectangle {
                        id: morphingBackground''')
if 'id: expandedContainer' in source and 'readonly property real frameInset:' not in source:
    source = replace(source, '''id: expandedContainer
                        x: floatingWidget.sidebarW
                        y: 0
                        height: parent.height
                        width: floatingWidget.currentExtraWidth''', '''id: expandedContainer
                        readonly property real frameInset: genesisSidebarOutline.visible ? genesisSidebarOutline.thick + 2 : 0
                        x: floatingWidget.sidebarW
                        y: frameInset
                        height: Math.max(0, parent.height - 2 * frameInset)
                        width: Math.max(0, floatingWidget.currentExtraWidth - frameInset)''')
source = source.replace(
    'let br = (typeof ThemeBackend !== "undefined" && ThemeBackend.borderRadius !== undefined) ? ThemeBackend.borderRadius : 8;',
    'let br = Config.rawSettings.theme?.genesisEdgeRadius ?? ThemeBackend.borderRadius;')
source = re.sub(r"(?m)^                        const tab = event.key - Qt.Key_1;\n"
                r"                        if \(Config.rawSettings.theme\?\.genesisTerminal[^\n]*\n"
                r"                            floatingWidget.activeIndex = tab;\n"
                r"                            event.accepted = true;\n"
                r"                            return;\n                        \}\n", "", source)
source = replace(source, """                    if (event.accepted) return;
                    if (event.key === Qt.Key_Tab) {""", """                    if (event.accepted) return;
                    if (event.key === Qt.Key_Escape) {
                        floatingWidget.closePanel();
                        event.accepted = true;
                        return;
                    }
                    if (!floatingWidget.hasInputFocus) {
                        if ([Qt.Key_Up, Qt.Key_Left, Qt.Key_Down, Qt.Key_Right].includes(event.key)) {
                            floatingWidget.cycleTab([Qt.Key_Up, Qt.Key_Left].includes(event.key) ? -1 : 1);
                            event.accepted = true;
                            return;
                        }
                    }
                    if (event.key === Qt.Key_Tab) {""")
# The attached surface and the foreground card share these radii.
for radius, size in (("containerRadius", 16), ("outerCornerRadius", 24)):
    source = replace(source, f"property real {radius}: s({size})",
                     f"property real {radius}: Config.rawSettings.theme?.genesisTerminal ? 0 : s({size})")
source = re.sub(r"(?m)^( +radius: )(?!Config\.rawSettings\.theme\?\.genesisTerminal)([^\n]+)$",
                r"\1Config.rawSettings.theme?.genesisTerminal ? 0 : (\2)", source)
source = re.sub(r"(?ms)^                        Rectangle \{\n"
                r"                            id: genesisConsoleHeader\n.*?"
                r"^                        \}\n\n", "", source)
source = replace(source, """                        Repeater {
                            id: moduleRepeater""", """                        Rectangle {
                            id: genesisConsoleHeader
                            readonly property bool terminal: Config.rawSettings.theme?.genesisTerminal === true
                            visible: terminal && floatingWidget.isExpanded
                            height: visible ? floatingWidget.s(51) : 0
                            anchors.top: parent.top
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.margins: floatingWidget.s(4)
                            z: 11
                            color: Qt.alpha(ThemeBackend.crust, ThemeBackend.elementOpacity)

                            Text {
                                anchors.left: parent.left
                                anchors.leftMargin: floatingWidget.s(6)
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.topMargin: floatingWidget.s(4)
                                text: "$ " + floatingWidget.getTabName(floatingWidget.activeIndex).toLowerCase()
                                font.family: "Monocraft"
                                font.pixelSize: floatingWidget.s(11)
                                color: ThemeBackend.text
                                elide: Text.ElideRight
                            }

                            Row {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                anchors.bottomMargin: floatingWidget.s(3)
                                Repeater {
                                    model: floatingWidget.tabModules
                                    delegate: Rectangle {
                                        required property var modelData
                                        required property int index
                                        readonly property bool selected: floatingWidget.activeIndex === index
                                        width: parent.width / floatingWidget.tabCount
                                        height: floatingWidget.s(23)
                                        color: selected ? Qt.alpha(ThemeBackend.primary, 0.16) : "transparent"
                                        border.width: selected ? 1 : 0
                                        border.color: Qt.alpha(ThemeBackend.primary, 0.45)
                                        Text {
                                            anchors.centerIn: parent
                                            text: (index + 1) + " " + modelData.id.replace("calculator", "calc")
                                            font.family: "Monocraft"
                                            font.pixelSize: floatingWidget.s(9)
                                            color: selected ? ThemeBackend.text : ThemeBackend.subtext1
                                        }
                                        MouseArea {
                                            anchors.fill: parent
                                            cursorShape: Qt.PointingHandCursor
                                            onClicked: floatingWidget.activeIndex = index
                                        }
                                    }
                                }
                            }

                            Rectangle {
                                anchors.left: parent.left
                                anchors.right: parent.right
                                anchors.bottom: parent.bottom
                                height: 1
                                color: Qt.alpha(ThemeBackend.primary, 0.32)
                            }
                        }

                        Repeater {
                            id: moduleRepeater""")
source = replace(source, """                                id: contentLoader
                                z: 10
                                anchors.fill: parent
                                anchors.topMargin: floatingWidget.s(4)""", """                                id: contentLoader
                                z: 10
                                anchors.fill: parent
                                anchors.topMargin: floatingWidget.s(4) + genesisConsoleHeader.height""")
source = replace(source, """                                            text: floatingWidget.getTabIcon(index)
                                            rotation:""", """                                            text: genesisConsoleHeader.terminal ? String(index + 1) : floatingWidget.getTabIcon(index)
                                            rotation:""")
source = replace(source, """                                            font.family: ThemeBackend.iconFont
                                            font.pixelSize: floatingWidget.s(14)
                                            font.bold: true
                                            color: barPill.isHovered""", """                                            font.family: genesisConsoleHeader.terminal ? ThemeBackend.fontFamily : ThemeBackend.iconFont
                                            font.styleName: genesisConsoleHeader.terminal ? ThemeBackend.genesisFontStyle : ""
                                            font.pixelSize: floatingWidget.s(14)
                                            font.bold: true
                                            color: barPill.isHovered""")
source = replace(source, 'text: "~ / " + floatingWidget.getTabName(floatingWidget.activeIndex).toLowerCase()',
    'text: "$ " + floatingWidget.getTabName(floatingWidget.activeIndex).toLowerCase()')
source = re.sub(r'(?m)^( +)color: isActive \? "transparent" : \(isPressed.*$',
    lambda match: match[1] + 'color: genesisConsoleHeader.terminal ? (isActive ? ThemeBackend.crust : "transparent") : ('
        + match[0].strip().removeprefix("color: ") + ')', source)
source = replace(source,
    'color: highlightGlass.active ? ThemeBackend.text : ThemeBackend.crust\n                                            rotation:',
    'color: genesisConsoleHeader.terminal ? ThemeBackend.text : (highlightGlass.active ? ThemeBackend.text : ThemeBackend.crust)\n'
    '                                            rotation:')
source = replace(source, 'text: floatingWidget.getTabName(index)\n                                            font.family:',
    'text: genesisConsoleHeader.terminal ? "[" + floatingWidget.getTabName(index) + "]" : floatingWidget.getTabName(index)\n'
    '                                            font.family:')
source = replace(source, '                    if (!floatingWidget.hasInputFocus) {\n                        if ([Qt.Key_Up',
    '                    if (!floatingWidget.hasInputFocus) {\n'
    '                        const tab = event.key - Qt.Key_1;\n'
    '                        if (Config.rawSettings.theme?.genesisTerminal && tab >= 0 && tab < floatingWidget.tabCount) {\n'
    '                            floatingWidget.activeIndex = tab;\n'
    '                            event.accepted = true;\n'
    '                            return;\n'
    '                        }\n'
    '                        if ([Qt.Key_Up')
source = replace(source, 'color: highlightGlass.active ? "transparent" : ThemeBackend.mauve',
    'color: genesisConsoleHeader.terminal ? Qt.alpha(ThemeBackend.primary, 0.15) : (highlightGlass.active ? "transparent" : ThemeBackend.mauve)')
source = replace(source, 'id: highlightGlass\n                                    anchors.fill: parent',
    'id: highlightGlass\n                                    visible: !genesisConsoleHeader.terminal\n                                    anchors.fill: parent')
write(floating, source)

sync_typography(asura, serpantinum)

registry = serpantinum / "qmldir"
source = registry.read_text()
entry = "GenesisKeycap 1.0 GenesisKeycap.qml"
if entry not in source.splitlines():
    write(registry, source.rstrip() + "\n" + entry + "\n")

usage_card = serpantinum / "reusables/display/SystemUsageCard.qml"
write(usage_card, replace(usage_card.read_text().replace(
    "Config.rawSettings.theme?.genesisWindowRadius ?? ThemeBackend.borderRadius", "ThemeBackend.borderRadius"),
    "    property real cardRadius: compact ? s(Math.max(0, ThemeBackend.clampedBorderRadius - 2)) : s(ThemeBackend.clampedBorderRadius)\n",
    """    readonly property real systemRadius: Math.max(0, ThemeBackend.borderRadius)
    property real cardRadius: Math.min(root.systemRadius, width / 2, height / 2)
"""))
write(usage_card, replace(usage_card.read_text(),
    "Math.min(iconSize / 2, s(ThemeBackend.borderRadius))",
    "Math.min(iconSize / 2, root.systemRadius)"))

draw = serpantinum / "quickactions/actions/DrawAction.qml"
source = replace(draw.read_text(), "import QtQuick.Layouts\n",
                 "import QtQuick.Layouts\nimport QtQuick.Effects\n")
source = source.replace("Config.rawSettings.theme?.genesisSekai?.radius ?? ThemeBackend.borderRadius", "ThemeBackend.borderRadius")
source = replace(source, """    Item {
        id: orientedRoot
        anchors.centerIn: parent""", """    Rectangle {
        id: drawingMask
        anchors.fill: orientedRoot
        visible: false
        layer.enabled: true
        radius: ThemeBackend.borderRadius
    }

    Item {
        id: orientedRoot
        anchors.centerIn: parent
        layer.enabled: width > 0 && height > 0 && drawingMask.radius > 0
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: drawingMask
            autoPaddingEnabled: false
        }""")
write(draw, source)

source = floating.read_text().replace(
    'const shownX = Math.floor(rightBound - sidebarW - s(4));\n'
    '                    const hiddenX = isSidebarVisible ? shownX : rightBound + s(20);\n'
    '                    return hiddenX + (shownX - hiddenX) * visibleProgress;',
    'return Math.floor(rightBound - sidebarW - s(4));')
source = source.replace(
    'floatingWidget.activeEdge === "right" ? floatingWidget.visibleProgress : 1',
    '["right", "bottom"].includes(floatingWidget.activeEdge) ? floatingWidget.visibleProgress : 1')
source = re.sub(r"(?m)^( +radius: )(?!Config\.rawSettings\.theme\?\.genesisTerminal)([^\n]+)$",
                r"\1Config.rawSettings.theme?.genesisTerminal ? 0 : (\2)", source)
write(floating, source)

# Leave the right-side controls inside the output while their surface opens.
source = replace(floating.read_text(),
                 """                    let hiddenX = rightBound + s(20);
                    let shownX = Math.round(rightBound - sidebarW);
                    return hiddenX + (shownX - hiddenX) * visibleProgress;""",
                 """                    return Math.floor(rightBound - sidebarW - s(4));""")
source = replace(source,
                 """                rotation: floatingWidget.targetRotation
                Behavior on rotation""",
                 """                rotation: floatingWidget.targetRotation
                opacity: ["right", "bottom"].includes(floatingWidget.activeEdge) ? floatingWidget.visibleProgress : 1
                Behavior on rotation""")
source = re.sub(r"(?m)^( +radius: )(?!Config\.rawSettings\.theme\?\.genesisTerminal)([^\n]+)$",
                r"\1Config.rawSettings.theme?.genesisTerminal ? 0 : (\2)", source)
write(floating, source)

source = floating.read_text()
for edge, dock in (("left", "Left"), ("right", "Right"), ("bottom", "Bottom")):
    source = source.replace(f'(barPosition === "{edge}") ? 0 : (isDockOn{dock}', f'(isDockOn{dock}')
    source = source.replace(f'(barPosition === "{edge}" || !isDockOn{dock})', f'(!isDockOn{dock})')
source = source.replace('|| edge === barPosition) return;', '|| (edge === "top" && edge === barPosition)) return;')
source = re.sub(r"(?m)^( +radius: )(?!Config\.rawSettings\.theme\?\.genesisTerminal)([^\n]+)$",
                r"\1Config.rawSettings.theme?.genesisTerminal ? 0 : (\2)", source)
write(floating, source)

source = floating.read_text()
source = replace(source, """                    let hiddenY = bottomBound + s(10) - baseSidebarH / 2 + sidebarW / 2;
                    let shownY = Math.round(bottomBound - sidebarW / 2 - baseSidebarH / 2);
                    return hiddenY + (shownY - hiddenY) * visibleProgress;""",
                 """                    return Math.floor(bottomBound - sidebarW / 2 - baseSidebarH / 2 - s(4));""")
source = source.replace('visible: !floatingWidget.visible && (lengthA > 0 || lengthB > 0)',
                        'visible: !floatingWidget.surfaceActive && (lengthA > 0 || lengthB > 0)')
source = re.sub(r"(?m)^( +radius: )(?!Config\.rawSettings\.theme\?\.genesisTerminal)([^\n]+)$",
                r"\1Config.rawSettings.theme?.genesisTerminal ? 0 : (\2)", source)
write(floating, source)
