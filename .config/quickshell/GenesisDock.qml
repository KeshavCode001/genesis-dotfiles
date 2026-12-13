import QtQuick
import QtQuick.Controls
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Wayland

Scope {
    id: root

    readonly property var defaults: ({
        enabled: true, edge: "bottom", size: 36, labels: false, opacity: -1, reserve: false, running: true, tintIcons: false,
        pins: "org.kde.dolphin, kitty, vivaldi-stable, com.microsoft.VSCode"
    })
    property var options: defaults
    readonly property bool vertical: options.edge === "left" || options.edge === "right"
    readonly property var entries: options.pins.split(",").map(id => id.trim()).filter(Boolean)
    readonly property var windows: ToplevelManager.toplevels.values
    readonly property var appIds: {
        const ids = [...entries]
        if (options.running) {
            for (const window of windows) {
                const id = entry(window.appId)?.id ?? window.appId
                if (id && !ids.some(pin => appKey(pin) === appKey(id))) ids.push(id)
            }
        }
        return ids
    }
    readonly property var display: Hyprland.focusedMonitor?.screen ?? Quickshell.screens[0]

    function setOption(key, value) {
        options = Object.assign({}, options, {[key]: value})
        store.setText(JSON.stringify(options, null, 2) + "\n")
    }

    function reset() {
        options = defaults
        store.setText(JSON.stringify(options, null, 2) + "\n")
    }

    function entry(id) {
        return DesktopEntries.heuristicLookup(id) ?? DesktopEntries.byId(id)
    }

    function appKey(id) {
        return (entry(id)?.id ?? id).toLowerCase().replace(/\.desktop$/, "")
    }

    FileView {
        id: store
        path: Quickshell.shellPath("state/dock.json")
        printErrors: false
        onLoaded: {
            try { root.options = Object.assign({}, root.defaults, JSON.parse(text())) } catch (_) {}
        }
    }

    PanelWindow {
        visible: root.options.enabled && !Theme.terminalDesktopActive && !!root.display
        screen: root.display
        anchors {
            top: root.options.edge === "top"
            bottom: root.options.edge === "bottom"
            left: root.options.edge === "left"
            right: root.options.edge === "right"
        }
        margins { top: 8; bottom: 8; left: 8; right: 8 }
        implicitWidth: buttons.implicitWidth + 12
        implicitHeight: buttons.implicitHeight + 12
        exclusionMode: ExclusionMode.Normal
        exclusiveZone: root.options.reserve ? (root.vertical ? implicitWidth : implicitHeight) : 0
        WlrLayershell.namespace: "genesis-dock"
        WlrLayershell.layer: WlrLayer.Top
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            color: Theme.alpha(Theme.bg, root.options.opacity < 0 ? Theme.barOpacity : root.options.opacity / 100)
            border.color: Theme.border
            radius: Theme.panelRadius
            SekaiFrame {
                anchors.fill: parent
                cornerRadius: parent.radius
            }
        }

        Grid {
            id: buttons
            anchors.centerIn: parent
            columns: root.vertical ? 1 : Math.max(1, root.appIds.length + 1)
            spacing: 4

            Repeater {
                model: ["", ...root.appIds]
                delegate: Button {
                    required property string modelData
                    readonly property var app: modelData ? root.entry(modelData) : null
                    readonly property var runningWindow: modelData
                        ? root.windows.find(window => root.appKey(window.appId) === root.appKey(modelData)) : null
                    readonly property string label: app?.name ?? (modelData || "Applications")
                    width: root.options.labels ? Math.max(root.options.size + 14, caption.implicitWidth + 12) : root.options.size + 8
                    height: root.options.size + (root.options.labels ? 23 : 8)
                    enabled: !!app || !!runningWindow || !modelData
                    hoverEnabled: true
                    Accessible.name: label
                    ToolTip.visible: hovered && !root.options.labels
                    ToolTip.text: label
                    background: Rectangle {
                        color: parent.hovered || parent.activeFocus ? Theme.alpha(Theme.accent, 0.22) : "transparent"
                        radius: Theme.panelRadius
                    }
                    contentItem: Item {
                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.top: parent.top
                            width: root.options.size - 5
                            height: width
                            source: Quickshell.iconPath(app?.icon || "view-app-grid", "application-x-executable")
                            layer.enabled: root.options.tintIcons
                            layer.effect: MultiEffect {
                                colorization: 1
                                colorizationColor: Theme.accent
                                autoPaddingEnabled: false
                            }
                        }
                        Rectangle {
                            visible: !!runningWindow
                            anchors.bottom: parent.bottom
                            anchors.horizontalCenter: parent.horizontalCenter
                            width: 8; height: 2
                            color: Theme.accent
                        }
                        Text {
                            id: caption
                            visible: root.options.labels
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            text: label
                            color: Theme.text
                            font.family: Theme.fontFamily
                            font.pixelSize: 11
                        }
                    }
                    onClicked: {
                        if (runningWindow) runningWindow.activate()
                        else if (app) app.execute()
                        else Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/rofi/settings.py", "--launch"])
                    }
                }
            }
        }
    }
}
