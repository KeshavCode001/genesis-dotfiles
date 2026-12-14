import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"

Column {
    id: root
    signal templatesRequested()
    property var prefs: ({})
    property var colors: ({})
    property bool inspect: false
    property bool advanced: true
    property bool overriddenOnly: false
    property string status: ""
    readonly property string home: Quickshell.env("HOME")
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || home + "/.local/state"
    readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || home + "/.cache"
    spacing: 8

    function apply(args) {
        status = ""
        update.command = ["python3", home + "/.config/43pr/bin/theme.py", ...args]
        update.running = true
    }

    FileView {
        path: root.stateHome + "/43pr/state.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.prefs = JSON.parse(text()) } catch (_) {} }
    }
    FileView {
        path: root.cacheHome + "/43pr/effective-palette.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.colors = JSON.parse(text()) } catch (_) {} }
    }
    Process {
        id: update
        stderr: StdioCollector {}
        onExited: code => root.status = code === 0 ? "Applied" : stderr.text.trim()
    }

    component ChoiceRow: Item {
        id: row
        property string label
        property var options: []
        property var labels: ({})
        property string current
        signal picked(string value)
        readonly property bool stacked: width < 560
        width: parent.width
        height: Math.max(36, buttons.y + buttons.implicitHeight)

        Text {
            width: row.stacked ? parent.width : parent.width * 0.40
            height: row.stacked ? 22 : parent.height
            verticalAlignment: Text.AlignVCenter
            text: row.label
            color: Theme.text
            font.family: Theme.fontFamily; font.weight: Theme.fontWeight
            font.pixelSize: Theme.textSizeBody
            elide: Text.ElideRight
        }
        Flow {
            id: buttons
            x: row.stacked ? 0 : parent.width * 0.41
            y: row.stacked ? 22 : 4
            width: parent.width - x
            spacing: 4
            layoutDirection: Qt.RightToLeft
            Repeater {
                model: [...row.options].reverse()
                delegate: BarPage.SmallButton {
                    required property string modelData
                    width: Math.min(buttons.width, Math.max(66, label.length * 8 + 18))
                    label: row.labels[modelData] ?? modelData.toUpperCase()
                    current: row.current === modelData
                    onClicked: row.picked(modelData)
                }
            }
        }
    }

    BarPage.Card {
        enabled: !update.running
        BarPage.GroupLabel { text: "THEME & PALETTE" }
        ChoiceRow {
            label: "DISPLAY"
            options: ["advanced", "overridden"]
            current: root.overriddenOnly ? "overridden" : root.advanced ? "advanced" : ""
            onPicked: value => {
                if (value === "advanced") {
                    root.advanced = !root.advanced
                    root.overriddenOnly = false
                } else {
                    root.overriddenOnly = !root.overriddenOnly
                    root.advanced = true
                }
            }
        }
        ChoiceRow {
            label: "THEME MODE"
            visible: !root.overriddenOnly || root.prefs.automatic_mode === true
            options: ["dark", "light", "auto"]
            current: root.prefs.automatic_mode ? "auto" : root.prefs.mode_appearance ?? "dark"
            onPicked: value => root.apply(["mode", value])
        }
        ChoiceRow {
            visible: !root.overriddenOnly || root.prefs.mode === "wallpaper" || root.prefs.preset !== "default"
            label: "PALETTE SOURCE"
            options: ["built-in", "wallpaper", "custom"]
            current: root.prefs.mode === "wallpaper" ? "wallpaper"
                : root.prefs.preset === "default" ? "built-in" : "custom"
            onPicked: value => {
                if (value === "custom") root.templatesRequested()
                else root.apply(value === "wallpaper" ? ["auto"] : ["default"])
            }
        }
        ChoiceRow {
            visible: root.advanced && (!root.overriddenOnly || !!root.prefs.wallpaper_scheme)
            label: "WALLPAPER GENERATION SCHEME"
            options: ["auto", "scheme-content", "scheme-tonal-spot", "scheme-vibrant", "scheme-monochrome"]
            labels: ({"scheme-content": "M3 Content", "scheme-tonal-spot": "Tonal Spot",
                      "scheme-vibrant": "Vibrant", "scheme-monochrome": "Monochrome"})
            current: root.prefs.wallpaper_scheme ?? "auto"
            onPicked: value => root.apply(["preference", "wallpaper_scheme", value])
        }
        Repeater {
            model: [
                ["TERMINAL COLORS", "standard_terminal_colors", ["palette", "standard"], root.prefs.standard_terminal_colors === true],
                ["PURE BLACK", "pure_black", ["off", "on"], root.prefs.pure_black === true],
                ["SYNC APP COLOR SCHEME", "sync_app_scheme", ["off", "on"], root.prefs.sync_app_scheme !== false]
            ]
            delegate: ChoiceRow {
                required property var modelData
                visible: root.advanced && (!root.overriddenOnly
                    || (modelData[1] === "sync_app_scheme" ? !modelData[3] : modelData[3]))
                label: modelData[0]
                options: modelData[2]
                current: options[modelData[3] ? 1 : 0]
                onPicked: value => root.apply(["preference", modelData[1], value === options[1] ? "on" : "off"])
            }
        }
        ChoiceRow {
            visible: root.advanced && !root.overriddenOnly
            label: "PALETTE INSPECTOR"
            options: ["show colors", "hide colors"]
            current: root.inspect ? "show colors" : "hide colors"
            onPicked: value => root.inspect = value === "show colors"
        }
        Flow {
            width: parent.width
            visible: root.inspect && root.advanced && !root.overriddenOnly
            spacing: 6
            Repeater {
                model: Object.keys(root.colors).filter(key => /^#[0-9a-f]{6}$/i.test(root.colors[key])).sort()
                delegate: Rectangle {
                    required property string modelData
                    width: 155
                    height: 28
                    color: Theme.alpha(Theme.bg, 0.7)
                    border.color: Theme.border
                    Rectangle {
                        x: 4; y: 4; width: 20; height: 20
                        color: root.colors[parent.modelData]
                    }
                    Text {
                        x: 28; anchors.verticalCenter: parent.verticalCenter
                        text: parent.modelData + "  " + root.colors[parent.modelData]
                        color: Theme.text
                        font.family: Theme.fontFamily; font.weight: Theme.fontWeight
                        font.pixelSize: 10
                        width: parent.width - x - 3
                        elide: Text.ElideRight
                    }
                }
            }
        }
        BarPage.GroupLabel { visible: root.advanced && !root.overriddenOnly; text: "EXPORT PALETTE AS PRESET" }
        TextField {
            id: presetName
            visible: root.advanced && !root.overriddenOnly
            width: parent.width
            placeholderText: "Preset name"
            color: Theme.text
            font.family: Theme.fontFamily; font.weight: Theme.fontWeight
            background: Rectangle { color: Theme.alpha(Theme.bg, 0.6); border.color: Theme.border }
            onAccepted: if (text.trim()) root.apply(["new", text.trim(), "current"])
        }
        BarPage.SmallButton {
            visible: root.advanced && !root.overriddenOnly
            width: 160
            label: "SAVE PRESET"
            buttonEnabled: presetName.text.trim().length > 0
            onClicked: root.apply(["new", presetName.text.trim(), "current"])
        }
        BarPage.SmallButton {
            width: 290
            label: "RESET PALETTE OPTIONS"
            onClicked: root.apply(["reset-appearance-preferences"])
        }
        BarPage.Note { visible: root.status !== ""; text: root.status }
    }
}
