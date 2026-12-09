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


asura, serpantinum = map(Path, sys.argv[1:])
modules = asura / "Modules"
picker = (modules / "WallpaperSelector.qml").read_text()
picker = replace(picker, '    property string appliedWallpaperUrl: ""', '''    property string appliedWallpaperUrl: ""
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
write(modules / "GenesisWallpaperSelector.qml", picker)

control_dir = modules / "Bar/Menus/ControlPanel"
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
write(dashboard, dashboard_text)

toggle = control_dir / "DashboardQuickToggle.qml"
toggle_text = replace(toggle.read_text(), '    signal clicked()',
    '    signal clicked()\n    signal contextRequested()')
toggle_text = replace(toggle_text, '            hoverEnabled: true',
    '            hoverEnabled: true\n            acceptedButtons: Qt.LeftButton | Qt.RightButton')
write(toggle, replace(toggle_text, '            onClicked: {',
    '            onClicked: mouse => {\n                if (mouse.button === Qt.RightButton) {\n'
    '                    root.contextRequested();\n                    return;\n                }'))

control = control_dir / "ControlPanel.qml"
control_text = re.sub(
    r"^ +(?:signal genesisSettings\(string page\)|signal genesisToggleNightLight\(\)|"
    r"property bool genesisNightLight: false|nightLightActive: root.genesisNightLight|"
    r"onGenesisSettings: page => root.genesisSettings\(page\)|"
    r"onGenesisToggleNightLight: root.genesisToggleNightLight\(\))\n",
    "", control.read_text(), flags=re.M)
control_text = replace(control_text, '    signal hideMenu()',
    '    signal hideMenu()\n    signal genesisSettings(string page)\n'
    '    signal genesisToggleNightLight()\n    property bool genesisNightLight: false')
write(control, replace(control_text, '                DashboardTab {',
    '                DashboardTab {\n                    nightLightActive: root.genesisNightLight\n'
    '                    onGenesisSettings: page => root.genesisSettings(page)\n'
    '                    onGenesisToggleNightLight: root.genesisToggleNightLight()'))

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
                color: Qt.alpha(Qt.tint(ThemeBackend.base,
                                Qt.alpha(ThemeBackend.primary, Config.rawSettings.theme?.genesisTint ?? 0.15)),
                                ThemeBackend.elementOpacity)
                blur: false'''
installed_tint = '''kind: "quickactions"
                color: Qt.alpha(Qt.tint(ThemeBackend.base, Qt.alpha(ThemeBackend.primary, 0.15)),
                                ThemeBackend.elementOpacity)
                blur: false'''
if surface_tint not in source:
    if installed_tint in source:
        existing = installed_tint
    elif 'kind: "quickactions"\n                blur: false' in source:
        existing = 'kind: "quickactions"\n                blur: false'
    else:
        existing = 'kind: "quickactions"'
    source = replace(source, existing, surface_tint)
source = replace(source, "            Item {\n                id: sidebarContainer",
    '''            GenesisKeycap {
                readonly property var card: sidebarSurface.rects[0]
                visible: sidebarSurface.visible && !!sidebarSurface.genesisFrame && !!card
                x: card?.x ?? 0
                y: card?.y ?? 0
                width: card?.w ?? 0
                height: card?.h ?? 0
                accent: ThemeBackend.primary
                secondary: ThemeBackend.sapphire
                radius: sidebarSurface.genesisFrame?.radius ?? 4
                stroke: sidebarSurface.genesisFrame?.stroke ?? 3
                depth: sidebarSurface.genesisFrame?.shadow ?? 5
            }

            Item {
                id: sidebarContainer''')
source = source.replace(
    'let br = (typeof ThemeBackend !== "undefined" && ThemeBackend.borderRadius !== undefined) ? ThemeBackend.borderRadius : 8;',
    'let br = Config.rawSettings.theme?.genesisEdgeRadius ?? ThemeBackend.borderRadius;')
write(floating, source)

for component in modules.rglob("*.qml"):
    text = component.read_text()
    themed = re.sub(
        r'font.family:\s*"(?:Google Sans[^"]*|GeistMono Nerd Font Propo|JetBrains(?:Mono Nerd Font Propo| Mono)|monospace|sans-serif)"',
        'font.family: "Monocraft"', text)
    write(component, themed)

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
write(floating, source)

source = floating.read_text()
for edge, dock in (("left", "Left"), ("right", "Right"), ("bottom", "Bottom")):
    source = source.replace(f'(barPosition === "{edge}") ? 0 : (isDockOn{dock}', f'(isDockOn{dock}')
    source = source.replace(f'(barPosition === "{edge}" || !isDockOn{dock})', f'(!isDockOn{dock})')
source = source.replace('|| edge === barPosition) return;', '|| (edge === "top" && edge === barPosition)) return;')
write(floating, source)

source = floating.read_text()
source = replace(source, """                    let hiddenY = bottomBound + s(10) - baseSidebarH / 2 + sidebarW / 2;
                    let shownY = Math.round(bottomBound - sidebarW / 2 - baseSidebarH / 2);
                    return hiddenY + (shownY - hiddenY) * visibleProgress;""",
                 """                    return Math.floor(bottomBound - sidebarW / 2 - baseSidebarH / 2 - s(4));""")
source = source.replace('visible: !floatingWidget.visible && (lengthA > 0 || lengthB > 0)',
                        'visible: !floatingWidget.surfaceActive && (lengthA > 0 || lengthB > 0)')
write(floating, source)
