import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"

ScrollView {
    id: page
    contentWidth: availableWidth
    clip: true
    property var settings: ({})
    property string status: ""
    readonly property string script: Quickshell.env("HOME") + "/.config/rofi/settings.py"
    readonly property var locations: ({
        northwest: "TOP LEFT", north: "TOP", northeast: "TOP RIGHT",
        west: "LEFT", center: "CENTER", east: "RIGHT",
        southwest: "BOTTOM LEFT", south: "BOTTOM", southeast: "BOTTOM RIGHT",
        bar: "ATTACH TO BAR", "slide-bottom": "SLIDE FROM BOTTOM"
    })

    function change(key, value) {
        settings = Object.assign({}, settings, {[key]: value});
        status = "";
    }

    Connections {
        target: Theme
        function onThemeTypeChanged() { load.running = true }
    }

    Process {
        id: load
        running: true
        command: ["python3", page.script]
        stdout: StdioCollector {
            onStreamFinished: {
                try { page.settings = JSON.parse(text); }
                catch (_) { page.status = "Could not load Rofi settings."; }
            }
        }
        onExited: code => { if (code !== 0) page.status = "Could not load Rofi settings."; }
    }

    Process {
        id: apply
        onExited: code => page.status = code === 0 ? "Applied. Reopen Rofi to see the changes."
                                                   : "Could not apply Rofi settings."
    }

    ScrollBar.vertical: ScrollBar {
        implicitWidth: 8
        contentItem: Rectangle {
            implicitWidth: 4
            radius: width / 2
            color: Theme.alpha(Theme.accent, 0.3)
        }
    }

    Column {
        width: page.availableWidth - 8
        spacing: 8

        Item {
            width: parent.width
            height: 26
            BarPage.SectionTitle {
                anchors.verticalCenter: parent.verticalCenter
                text: "ROFI"
            }
            BarPage.SmallButton {
                anchors.right: parent.right
                width: 74
                label: "APPLY"
                buttonEnabled: page.settings.position !== undefined && !apply.running
                current: buttonEnabled
                onClicked: {
                    apply.command = ["python3", page.script, JSON.stringify(page.settings)];
                    apply.running = true;
                }
            }
        }

        BarPage.Note { visible: page.status !== ""; text: page.status }

        BarPage.Card {
            BarPage.GroupLabel { text: "PLACEMENT" }
            BarPage.Note {
                text: Theme.themeType === "terminal" ? "Terminal launcher"
                    : Theme.themeType === "sekai" ? "Sekai Pop launcher" : "Minimal launcher"
            }
            BarPage.Cols {
                cols: 3
                Repeater {
                    model: Object.keys(page.locations)
                    delegate: BarPage.SmallButton {
                        required property string modelData
                        width: parent.cellWidth
                        label: page.locations[modelData]
                        current: page.settings.position === modelData
                        onClicked: page.change("position", modelData)
                    }
                }
            }
        }

        BarPage.Card {
            BarPage.GroupLabel { text: "APPEARANCE" }
            BarPage.Note {
                text: page.settings.followTheme === false ? "Custom launcher radius and opacity are active."
                    : Theme.themeType === "terminal" ? "Follows Terminal window opacity and square corners."
                    : "Uses the active desktop theme's launcher colors and opacity."
            }
            BarPage.ToggleRow {
                visible: Theme.themeType !== "terminal" && ["bar", "slide-bottom"].includes(page.settings.position)
                label: "SLIDE ANIMATION"
                checked: page.settings.barSlide ?? true
                onToggled: value => page.change("barSlide", value)
            }
            BarPage.Cols {
                Repeater {
                    model: [
                        {key: "width", label: "WIDTH", min: 420, max: 1600},
                        {key: "height", label: "HEIGHT", min: 3, max: 16, unit: " rows"},
                        {key: "inset", label: "EDGE INSET", min: 0, max: 80},
                        {key: "border", label: "BORDER WIDTH", min: 0, max: 6},
                        {key: "fontSize", label: "FONT SIZE", min: 8, max: 28, unit: " pt"},
                        {key: "rowPadding", label: "ROW PADDING", min: 0, max: 16},
                        {key: "spacing", label: "ROW SPACING", min: 0, max: 16},
                        {key: "iconSize", label: "ICON SIZE", min: 12, max: 48}
                    ]
                    delegate: BarPage.BarSlider {
                        required property var modelData
                        label: modelData.label
                        from: modelData.min
                        to: modelData.max
                        unit: modelData.unit ?? " px"
                        value: page.settings[modelData.key] ?? from
                        onMoved: value => page.change(modelData.key, value)
                    }
                }
                BarPage.ToggleRow {
                    label: "BACKDROP BLUR"
                    checked: page.settings.blur === true
                    onToggled: value => page.change("blur", value)
                }
                BarPage.ToggleRow {
                    visible: Theme.themeType !== "terminal"
                    label: "WALLPAPER PREVIEW"
                    checked: page.settings.appPreview === true
                    onToggled: value => page.change("appPreview", value)
                }
            }
        }
        BarPage.Card {
            BarPage.GroupLabel { text: "APPLICATION LIST" }
            Repeater {
                model: [["font", "Font family"], ["prompt", "Search placeholder"]]
                delegate: Column {
                    required property var modelData
                    width: parent.width
                    spacing: 4
                    BarPage.GroupLabel { text: modelData[1] }
                    TextField {
                        width: parent.width
                        Accessible.name: modelData[1]
                        text: page.settings[modelData[0]] ?? ""
                        maximumLength: 120
                        color: Theme.text
                        font.family: Theme.fontFamily; font.weight: Theme.fontWeight
                        onTextEdited: page.change(modelData[0], text)
                        background: Rectangle { color: Theme.alpha(Theme.bg, 0.65); border.color: Theme.border }
                    }
                }
            }
            BarPage.Cols {
                Repeater {
                    model: [
                        ["icons", "APP ICONS"], ["scrollbar", "SCROLLBAR"],
                        ["searchSort", "SORT MATCHES"], ["caseSensitive", "CASE-SENSITIVE SEARCH"],
                        ["cycle", "WRAP SELECTION"], ["clickToExit", "CLICK OUTSIDE TO CLOSE"],
                        ["followTheme", "FOLLOW DESKTOP RADIUS AND OPACITY"]
                    ]
                    delegate: BarPage.ToggleRow {
                        required property var modelData
                        label: modelData[1]
                        checked: page.settings[modelData[0]] === true
                        onToggled: value => page.change(modelData[0], value)
                    }
                }
            }
            BarPage.BarChoice {
                label: "SEARCH MATCHING"
                options: ["normal", "fuzzy", "prefix", "glob", "regex"]
                current: page.settings.match ?? "normal"
                onPicked: value => page.change("match", value)
            }
            BarPage.BarSlider {
                visible: page.settings.followTheme === false
                label: "LAUNCHER OPACITY"
                from: 20; to: 100; step: 1; unit: "%"
                value: page.settings.opacity ?? 80
                onMoved: value => page.change("opacity", value)
            }
            BarPage.BarSlider {
                visible: page.settings.followTheme === false
                label: "CORNER RADIUS"
                from: 0; to: 40; step: 1; unit: " px"
                value: page.settings.radius ?? 0
                onMoved: value => page.change("radius", value)
            }
        }

        BarPage.Card {
            BarPage.GroupLabel { text: "ADVANCED RASI" }
            BarPage.BarChoice {
                label: "LAUNCHER OPTIONS"
                options: ["edit rasi", "reset draft"]
                onPicked: value => {
                    if (value === "edit rasi")
                        Quickshell.execDetached(["python3", page.script, "--edit-advanced"])
                    else {
                        load.command = ["python3", page.script, "--defaults"]
                        load.running = true
                        page.status = "Defaults loaded. Apply to save."
                    }
                }
            }
        }
    }
}
