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

    Process {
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
                text: Theme.themeType === "terminal" ? "Square corners and Window Opacity. Placement changes apply without animation."
                                                   : "Corner radius follows Overview. Opacity follows Waybar."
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
                        {key: "border", label: "BORDER WIDTH", min: 0, max: 6}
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
                    checked: page.settings.wallpaper === true
                    onToggled: value => page.change("wallpaper", value)
                }
            }
        }
    }
}
