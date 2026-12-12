import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root
    property string label: ""
    property int percent: 0
    property bool muted: false
    property var targetScreen: null

    function show(name, value, isMuted) {
        targetScreen = Hyprland.focusedMonitor?.screen ?? Quickshell.screens[0]
        label = name
        percent = Math.max(0, Math.min(150, Math.round(value)))
        muted = isMuted
        hide.restart()
    }

    Timer { id: hide; interval: 1250 }

    IpcHandler {
        target: "levelindicator"
        function brightness(percent: int): void { root.show("Brightness", percent, false) }
    }

    LazyLoader {
        active: hide.running
        PanelWindow {
            screen: root.targetScreen
            anchors.bottom: true
            margins.bottom: 18
            implicitWidth: Math.min(340, (screen?.width ?? 372) - 32)
            implicitHeight: 52
            exclusionMode: ExclusionMode.Normal
            color: "transparent"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "genesis-level-indicator"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region {}

            Rectangle {
                anchors.fill: parent
                radius: Theme.panelRadius
                color: Theme.alpha(Theme._bgBase, Theme.windowOpacity)
                border.color: Theme.borderAccent
                border.width: 1

                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 15
                    anchors.rightMargin: 15
                    spacing: 12

                    Text {
                        text: root.label
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.preferredHeight: 6
                        color: Theme.trackBg
                        Rectangle {
                            width: parent.width * (root.muted ? 0 : Math.min(root.percent, 100) / 100)
                            height: parent.height
                            color: Theme.accentSolid
                        }
                    }

                    Text {
                        text: root.muted ? "Mute" : root.percent + "%"
                        color: Theme.text
                        font.family: Theme.fontFamily
                        font.pixelSize: 15
                    }
                }
            }
        }
    }
}
