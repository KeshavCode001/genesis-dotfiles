import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "SettingsPages"

Scope {
    id: root
    property bool opened: false
    property bool editing: false
    property var targetScreen: null

    IpcHandler {
        target: "cheatsheet"
        function toggle(): void {
            if (!root.opened) {
                root.targetScreen = Hyprland.focusedMonitor?.screen ?? Quickshell.screens[0];
                root.editing = false;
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
                            model: ["Keybinds", "Edit keybinds"]
                            delegate: Rectangle {
                                required property string modelData
                                required property int index
                                width: card.px(144)
                                height: card.px(34)
                                color: "transparent"
                                Text {
                                    anchors.centerIn: parent
                                    text: modelData
                                    color: root.editing === (index === 1) ? Theme.accentSolid : Theme.textDim
                                    font.family: Theme.fontFamily
                                    font.pixelSize: card.px(12)
                                }
                                Rectangle {
                                    anchors.bottom: parent.bottom
                                    width: parent.width
                                    height: 2
                                    color: root.editing === (index === 1) ? Theme.accentSolid : Theme.accent
                                }
                                MouseArea { anchors.fill: parent; onClicked: root.editing = index === 1 }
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

                    Flickable {
                        id: scroll
                        anchors.fill: parent
                        anchors.margins: card.px(22)
                        anchors.topMargin: card.px(108)
                        visible: !root.editing
                        clip: true
                        contentWidth: width
                        contentHeight: overview.height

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
                    }
                }
            }
        }
    }
}
