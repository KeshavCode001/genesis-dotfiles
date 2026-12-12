import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "SettingsPages"

Scope {
    id: root
    property bool opened: false
    property int pageIndex: 0
    readonly property bool editing: pageIndex === 2
    property var liveBinds: []
    property string query: ""
    property string bindStatus: ""
    readonly property var visibleBinds: liveBinds.filter(row =>
        (row.chord + " " + row.label + " " + row.scope).toLowerCase().includes(query.trim().toLowerCase()))

    Process {
        id: live
        command: ["hyprctl", "-j", "binds"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.liveBinds = JSON.parse(text).map(bind => {
                        const names = ["Shift", "Caps", "Ctrl", "Alt", "Num", "Mod3", "Super", "Mod5"];
                        const keys = [6, 2, 1, 0, 3, 4, 5, 7].filter(i => (bind.modmask & (1 << i)) !== 0).map(i => names[i]);
                        keys.push(bind.key || (bind.keycode ? "code:" + bind.keycode : "Any key"));
                        const chord = keys.join(" + ");
                        const normalize = val => val.toLowerCase().replace(/\s/g, "");
                        const known = bind.submap === "" ? (editorProxy.lookup(chord, normalize)
                            || ({
                                "super+ctrl+space": "Desktop actions",
                                "super+ctrl+return": "Open TermOS",
                                "ctrl+mouse_up": "Previous workspace",
                                "ctrl+mouse_down": "Next workspace"
                            })[normalize(chord)]) : "";
                        const dispatcher = String(bind.dispatcher || "").replace(/^HL\.Dispatcher\((.*)\)$/, "$1");
                        const label = bind.description || known || (dispatcher.startsWith("function:")
                            ? "Lua action" : dispatcher.replace(/_/g, " "));
                        return { chord, label, scope: (bind.submap || "Desktop")
                                 + (bind.release ? " · Release" : "") + (bind.longPress ? " · Hold" : "") };
                    });
                } catch (_) { root.bindStatus = "Could not read Hyprland bindings."; }
            }
        }
    }
    property var browserBinds: ({})
    Process {
        id: browser
        command: ["sh", "-c",
            "if [ -x \"$HOME/.local/share/uv/tools/qutebrowser/bin/python\" ]; then "
            + "exec \"$HOME/.local/share/uv/tools/qutebrowser/bin/python\" \"$1\"; fi; exec python3 \"$1\"",
            "qutebrowser-bindings", Quickshell.env("HOME") + "/.config/quickshell/qutebrowser-bindings.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.browserBinds = JSON.parse(text); } catch (_) { root.browserBinds = ({}); }
            }
        }
    }

    // Friendly names come from the same definitions as the editable shortcut page.
    QtObject {
        id: editorProxy
        property var entries: []
        function lookup(chord, normalize) {
            const key = normalize(chord);
            const match = entries.find(row => normalize(row.chord) === key);
            return match ? match.label : "";
        }
    }
    property var targetScreen: null

    IpcHandler {
        target: "cheatsheet"
        function toggle(): void {
            if (!root.opened) {
                root.targetScreen = Hyprland.focusedMonitor?.screen ?? Quickshell.screens[0];
                root.pageIndex = 0;
                root.query = "";
                root.bindStatus = "";
                live.running = true;
                browser.running = true;
            }
            root.opened = !root.opened;
        }
    }

    LazyLoader {
        active: root.opened
        PanelWindow {
            screen: root.targetScreen
            anchors { top: true; bottom: true; left: true; right: true }
            color: "transparent"
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "43pr-cheatsheet"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            mask: Region { item: card }

            FocusScope {
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: root.opened = false

                Rectangle {
                    id: card
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 32, 1280)
                    height: Math.min(parent.height - 32, 690)
                    readonly property real uiScale: Math.max(1, Math.min(1.34, width / 950, height / 510))
                    function px(value) { return Math.round(value * uiScale); }
                    radius: Theme.panelRadius
                    color: Theme.bg
                    border.color: Theme.accent
                    border.width: Theme.themeType === "sekai" ? 0 : 1
                    clip: true

                    SekaiFrame {
                        anchors.fill: parent
                        cornerRadius: card.radius
                        z: 10
                    }

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: card.px(18)
                        text: "Cheat sheet"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: card.px(19)
                    }

                    Text {
                        anchors.right: parent.right
                        anchors.top: parent.top
                        anchors.margins: 18
                        text: "×"
                        color: closeArea.containsMouse ? Theme.accentSolid : Theme.textDim
                        font.pixelSize: card.px(20)
                        MouseArea {
                            id: closeArea
                            anchors.fill: parent
                            hoverEnabled: true
                            onClicked: root.opened = false
                        }
                    }

                    Row {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: card.px(55)
                        Repeater {
                            model: ["All bindings", "Overview", "Edit keybinds"]
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                width: card.px(144)
                                height: card.px(34)
                                color: activeFocus ? Theme.bgCard : "transparent"
                                activeFocusOnTab: true
                                Keys.onReturnPressed: root.pageIndex = index
                                Keys.onSpacePressed: root.pageIndex = index
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: root.pageIndex === index ? Theme.accentSolid : Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: card.px(12)
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: 2
                                    color: root.pageIndex === index ? Theme.accentSolid : Theme.accent
                                }
                                MouseArea { anchors.fill: parent; onClicked: root.pageIndex = index }
                            }
                        }
                    }

                    KeybindsPage {
                        id: editor
                        anchors.fill: parent
                        anchors.margins: card.px(22)
                        anchors.topMargin: card.px(108)
                        visible: root.editing
                        onCloseRequested: root.opened = false
                    }

                    Item {
                        id: livePage
                        anchors.fill: parent
                        anchors.margins: card.px(22)
                        anchors.topMargin: card.px(108)
                        visible: root.pageIndex === 0
                        onVisibleChanged: { if (visible) search.forceActiveFocus() }
                        Component.onCompleted: {
                            editorProxy.entries = editor.bindDefs.map(bind => ({
                                label: bind.label, chord: (bind.noSuper ? "" : "SUPER + ") + editor.prettyKey(bind.id)
                            })).concat(editor.fixedBinds, editor.customBinds.map(bind => ({
                                label: bind.label, chord: editor.prettyKey(bind.id)
                            })));
                            if (visible) search.forceActiveFocus();
                        }

                        TextField {
                            id: search
                            width: parent.width
                            text: root.query
                            placeholderText: "Filter by key, action, or submap"
                            font.family: Theme.fontFamily
                            color: Theme.text
                            placeholderTextColor: Theme.textDim
                            onTextEdited: { root.query = text; rows.positionViewAtBeginning() }
                            background: Rectangle {
                                color: Theme.bgCard
                                border.color: Theme.accent
                                radius: Theme.panelRadius
                            }
                            Keys.onDownPressed: {
                                if (rows.count > 0) {
                                    rows.currentIndex = 0;
                                    rows.forceActiveFocus();
                                }
                            }
                        }
                        Text {
                            id: countLabel
                            anchors.top: search.bottom
                            anchors.topMargin: 7
                            text: root.bindStatus || (root.visibleBinds.length + " / " + root.liveBinds.length + " bindings")
                            color: Theme.textDim
                            font.family: Theme.fontFamily
                        }
                        ListView {
                            id: rows
                            anchors.top: countLabel.bottom
                            anchors.topMargin: 8
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.bottom: parent.bottom
                            clip: true
                            activeFocusOnTab: true
                            keyNavigationEnabled: true
                            model: root.visibleBinds
                            ScrollBar.vertical: ScrollBar {}
                            Keys.onPressed: event => {
                                if ([Qt.Key_PageDown, Qt.Key_PageUp, Qt.Key_Home, Qt.Key_End].includes(event.key)) {
                                    const page = Math.max(1, Math.floor(height / card.px(30)));
                                    const next = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? count - 1
                                        : currentIndex + (event.key === Qt.Key_PageDown ? page : -page);
                                    currentIndex = Math.max(0, Math.min(count - 1, next));
                                    event.accepted = true;
                                }
                            }
                            delegate: Rectangle {
                                required property var modelData
                                required property int index
                                width: rows.width
                                height: card.px(30)
                                color: rows.activeFocus && rows.currentIndex === index ? Theme.bgCard : "transparent"
                                Text {
                                    x: 8; width: parent.width * 0.35
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.chord
                                    color: Theme.accentSolid
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                }
                                Text {
                                    x: parent.width * 0.36; width: parent.width * 0.39
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.label
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                }
                                Text {
                                    x: parent.width * 0.76; width: parent.width * 0.23
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: modelData.scope
                                    color: Theme.textDim
                                    font.family: Theme.fontFamily
                                    elide: Text.ElideRight
                                }
                            }
                        }
                    }

                    Flickable {
                        id: scroll
                        anchors.fill: parent
                        anchors.margins: card.px(22)
                        anchors.topMargin: card.px(108)
                        visible: root.pageIndex === 1
                        clip: true
                        contentWidth: width
                        contentHeight: browserSection.y + browserSection.height
                        ScrollBar.vertical: ScrollBar {}
                        activeFocusOnTab: true
                        Keys.onPressed: event => {
                            if (![Qt.Key_Up, Qt.Key_Down, Qt.Key_PageUp, Qt.Key_PageDown, Qt.Key_Home, Qt.Key_End].includes(event.key)) return;
                            const step = event.key === Qt.Key_Up || event.key === Qt.Key_Down ? 38 : height * 0.85;
                            const limit = Math.max(0, contentHeight - height);
                            contentY = event.key === Qt.Key_Home ? 0 : event.key === Qt.Key_End ? limit
                                : Math.max(0, Math.min(limit, contentY + (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp ? -step : step)));
                            event.accepted = true;
                        }

                        Grid {
                            id: overview
                            width: scroll.width
                            columns: width >= 1040 ? 4 : width >= 550 ? 2 : 1
                            columnSpacing: card.px(20)
                            rowSpacing: card.px(20)
                            Repeater {
                                model: [
                                    [{ title: "Shell", ids: ["launcher", "cheat_sheet", "sidepanel", "bar", "panel_mode", "theme", "opacity", "layout"] },
                                     { title: "Custom", ids: [] }],
                                    [{ title: "Window", ids: ["fx_focus", "fx_move", "close", "float", "fullscreen"] },
                                     { title: "Workspace", ids: ["fx_ws", "fx_ws_move", "fx_canvas", "fx_canvas_pan"] }],
                                    [{ title: "Session", ids: ["lock", "power", "mic"] },
                                     { title: "Apps", ids: ["terminal", "files", "browser", "settings", "todo"] }],
                                    [{ title: "Utilities", ids: ["clipboard", "colorpicker", "wallpapers", "shot", "shot_area", "record", "ocr"] }]
                                ]
                                delegate: Column {
                                    required property var modelData
                                    width: (overview.width - overview.columnSpacing * (overview.columns - 1)) / overview.columns
                                    spacing: card.px(18)
                                    Repeater {
                                        model: modelData
                                        delegate: Column {
                                            required property var modelData
                                            width: parent.width
                                            visible: modelData.title !== "Custom" || editor.customBinds.length > 0
                                            spacing: card.px(6)
                                            Text {
                                                text: modelData.title
                                                color: Theme.text
                                                font.family: Theme.fontFamily
                                                font.pixelSize: card.px(15)
                                            }
                                            Repeater {
                                                model: modelData.title === "Custom" ? editor.customBinds.map(bind => ({
                                                    label: bind.label, chord: editor.prettyKey(bind.id)
                                                })) : modelData.ids.map(id => {
                                                    const fixed = editor.fixedBinds.find(bind => bind.id === id);
                                                    if (fixed) return fixed;
                                                    const bind = editor.bindDefs.find(bind => bind.id === id);
                                                    return { label: bind.label, chord: (bind.noSuper ? "" : "SUPER + ") + editor.prettyKey(id) };
                                                })
                                                delegate: Row {
                                                    required property var modelData
                                                    width: parent.width
                                                    spacing: card.px(8)
                                                    Flow {
                                                        width: parent.width * 0.48
                                                        spacing: card.px(3)
                                                        Repeater {
                                                            model: modelData.chord.split(" + ")
                                                            delegate: Rectangle {
                                                                required property string modelData
                                                                width: keyLabel.implicitWidth + card.px(8)
                                                                height: card.px(20)
                                                                radius: Math.min(4, Theme.radius)
                                                                color: Qt.alpha(Theme.accentSolid, 0.08)
                                                                border.color: Qt.alpha(Theme.accentSolid, 0.55)
                                                                Text {
                                                                    id: keyLabel
                                                                    anchors.centerIn: parent
                                                                    text: modelData === "SUPER" ? "Win" : modelData
                                                                    color: Theme.text
                                                                    font.family: Theme.fontFamily
                                                                    font.pixelSize: card.px(10)
                                                                }
                                                            }
                                                        }
                                                    }
                                                    Text {
                                                        width: parent.width * 0.52 - parent.spacing
                                                        text: modelData.label
                                                        wrapMode: Text.Wrap
                                                        color: Theme.textDim
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: card.px(11)
                                                        topPadding: card.px(3)
                                                    }
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        Column {
                            id: browserSection
                            y: overview.height + card.px(24)
                            width: scroll.width
                            spacing: card.px(5)
                            Text {
                                text: "Qutebrowser shortcuts"
                                color: Theme.accentSolid
                                font.family: Theme.fontFamily
                                font.pixelSize: card.px(17)
                            }
                            Repeater {
                                model: Object.keys(root.browserBinds)
                                delegate: Column {
                                    id: modeSection
                                    required property string modelData
                                    width: browserSection.width
                                    Text {
                                        text: modeSection.modelData.toUpperCase()
                                        color: Theme.accentSolid
                                        font.family: Theme.fontFamily
                                        topPadding: 12
                                        bottomPadding: 4
                                    }
                                    Repeater {
                                        model: root.browserBinds[modeSection.modelData]
                                        delegate: Row {
                                            required property var modelData
                                            width: browserSection.width
                                            spacing: 12
                                            Item {
                                                width: browserSection.width * 0.23
                                                height: card.px(20)
                                                Rectangle {
                                                    width: browserKey.implicitWidth + card.px(8)
                                                    height: card.px(20)
                                                    radius: Math.min(4, Theme.panelRadius)
                                                    color: Qt.alpha(Theme.accentSolid, 0.08)
                                                    border.color: Qt.alpha(Theme.accentSolid, 0.55)
                                                    Text {
                                                        id: browserKey
                                                        anchors.centerIn: parent
                                                        text: modelData.key.replace(/^<|>$/g, "")
                                                        textFormat: Text.PlainText
                                                        color: Theme.text
                                                        font.family: Theme.fontFamily
                                                        font.pixelSize: card.px(10)
                                                    }
                                                }
                                            }
                                            Text {
                                                width: browserSection.width * 0.74
                                                text: modelData.command
                                                textFormat: Text.PlainText
                                                font.pixelSize: card.px(11)
                                                wrapMode: Text.WrapAnywhere
                                                color: Theme.text
                                                font.family: Theme.fontFamily
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
