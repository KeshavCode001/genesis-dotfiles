import QtQuick
import QtQuick.Controls
import QtQuick.Controls as Controls
import QtQuick.Layouts
import ".."

ScrollView {
    id: page
    property var widgetState: null
    signal closeRequested()
    contentWidth: availableWidth
    clip: true

    component LabelText: Text {
        color: Theme.textDim
        font.family: Theme.fontFamily; font.weight: Theme.fontWeight
        font.pixelSize: Theme.textSizeBody
        font.letterSpacing: 1
    }

    component Pill: Button {
        id: pill
        checkable: false
        implicitHeight: 26
        leftPadding: 12
        rightPadding: 12
        contentItem: LabelText {
            text: pill.text
            color: pill.checked ? Theme.accentSolid : Theme.text
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            font.bold: true
        }
        background: Rectangle {
            radius: Theme.radius
            color: pill.checked || pill.hovered ? Theme.alpha(Theme.accent, 0.10) : "transparent"
            border.width: 1
            border.color: pill.checked || pill.activeFocus ? Theme.accent : Theme.border
        }
    }

    component SettingChoices: RowLayout {
        id: choices
        required property string label
        required property string widget
        required property string field
        required property var options
        Layout.fillWidth: true
        spacing: 5

        LabelText {
            text: choices.label
            color: Theme.accent2
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: choices.options
            Pill {
                required property var modelData
                text: modelData[0]
                checked: page.widgetState?.settings[choices.widget]?.[choices.field] === modelData[1]
                onClicked: page.widgetState?.update(choices.widget, choices.field, modelData[1])
            }
        }
    }

    component SettingSlider: ColumnLayout {
        id: control
        required property string label
        required property string field
        required property string widget
        property int minimum: 0
        property int maximum: 100
        property string unit: "%"
        readonly property bool commitOnRelease: widget === "visualizer" && ["bars", "frameRate"].includes(field)
        property bool pendingCommit: false
        spacing: 1
        Layout.fillWidth: true

        RowLayout {
            Layout.fillWidth: true
            LabelText { text: control.label }
            Item { Layout.fillWidth: true }
            LabelText { text: Math.round(slider.value) + control.unit; color: Theme.accent2 }
        }

        Controls.Slider {
            id: slider
            Layout.fillWidth: true
            implicitHeight: 20
            from: control.minimum
            to: control.maximum
            stepSize: 1
            value: page.widgetState?.settings[control.widget]?.[control.field] ?? from
            onMoved: {
                if (control.commitOnRelease && pressed)
                    control.pendingCommit = true;
                else
                    page.widgetState?.update(control.widget, control.field, Math.round(value));
            }
            onPressedChanged: {
                if (!pressed && control.pendingCommit) {
                    control.pendingCommit = false;
                    page.widgetState?.update(control.widget, control.field, Math.round(value));
                }
            }
            Accessible.name: control.label
            background: Rectangle {
                x: slider.leftPadding
                y: (slider.height - height) / 2
                width: slider.availableWidth
                height: 4
                radius: 2
                color: Theme.border
                Rectangle {
                    width: slider.visualPosition * parent.width
                    height: parent.height
                    radius: 2
                    color: Theme.accent
                }
            }
            handle: Rectangle {
                x: slider.leftPadding + slider.visualPosition * (slider.availableWidth - width)
                y: (slider.height - height) / 2
                implicitWidth: 12
                implicitHeight: 12
                radius: width / 2
                color: Theme.accentSolid
            }
        }
    }

    Column {
        width: page.availableWidth
        spacing: 12

        Rectangle {
            width: parent.width
            height: editControls.implicitHeight + 20
            radius: Theme.radius
            color: "transparent"
            border.width: 1
            border.color: Theme.border

            RowLayout {
                id: editControls
                x: 10
                y: 10
                width: parent.width - 20
                spacing: 10

                LabelText {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    text: "Drag a widget to move it. Pull any corner to resize it."
                }

                Pill {
                    text: "EDIT ON DESKTOP"
                    onClicked: {
                        if (!page.widgetState) return;
                        page.widgetState.editing = true;
                        page.closeRequested();
                    }
                }
            }
        }

        Repeater {
            model: [
                { key: "visualizer", title: "AUDIO VISUALIZER" },
                { key: "clock", title: "CLOCK" },
                { key: "media", title: "NOW PLAYING" },
                { key: "lyrics", title: "LYRICS" },
                { key: "battery", title: "BATTERY" },
                { key: "system", title: "SYSTEM MONITOR" },
                { key: "date", title: "DATE" },
                { key: "photo", title: "PHOTO" },
                { key: "timer", title: "COUNTDOWN TIMER" },
                { key: "fact", title: "FUN FACT" },
                { key: "activity", title: "WINDOW ACTIVITY" }
            ]

            Column {
                id: section
                required property var modelData
                readonly property string widget: modelData.key
                readonly property bool circle: page.widgetState?.settings[widget]?.shape === "circle"
                property bool expanded: false
                readonly property bool shown: page.widgetState?.settings[widget]?.enabled ?? false
                width: parent.width
                spacing: 6

                LabelText {
                    text: section.modelData.title
                    font.pixelSize: Theme.textSizeSection
                    font.bold: true
                    font.letterSpacing: 2
                    color: Theme.text
                }

                Rectangle {
                    width: parent.width
                    height: fields.implicitHeight + 20
                    radius: Theme.radius
                    color: "transparent"
                    border.width: 1
                    border.color: Theme.border

                    ColumnLayout {
                        id: fields
                        x: 10
                        y: 10
                        width: parent.width - 20
                        spacing: 8

                        RowLayout {
                            Layout.fillWidth: true
                            LabelText { text: "SHOW ON DESKTOP"; color: Theme.accent2 }
                            Item { Layout.fillWidth: true }
                            Pill {
                                text: "OFF"
                                checked: !section.shown
                                onClicked: page.widgetState?.update(section.widget, "enabled", false)
                            }
                            Pill {
                                text: "ON"
                                checked: section.shown
                                onClicked: page.widgetState?.update(section.widget, "enabled", true)
                            }
                            Pill { text: section.expanded ? "LESS" : "OPTIONS"; onClicked: section.expanded = !section.expanded }
                            Pill { text: "RESET"; onClicked: page.widgetState?.reset(section.widget) }
                        }

                        Loader {
                            Layout.fillWidth: true
                            active: section.expanded
                            sourceComponent: ColumnLayout {
                                spacing: 8
                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 14
                                    Repeater {
                                        model: [
                                            ["FONT SIZE (0 = AUTO)", "fontSize", 0, 100, " px"],
                                            ["FONT WEIGHT", "fontWeight", 100, 900, ""],
                                            ["CORNER RADIUS (−1 = SYSTEM)", "cornerRadius", -1, 60, " px"],
                                            ["BORDER WIDTH", "borderWidth", 0, 12, " px"],
                                            ["CONTENT PADDING", "padding", 0, 40, " px"]
                                        ].filter(entry => entry[1] !== "fontSize" || section.widget !== "clock"
                                            || !["split", "tower"].includes(page.widgetState?.settings.clock.display))
                                            .concat(["timer", "battery"].includes(section.widget) ? [["RING WIDTH", "meterWidth", 1, 20, " px"]] : [])
                                            .concat(section.widget === "timer" ? [["DURATION", "minutes", 1, 180, " min"]] : [])
                                        delegate: SettingSlider {
                                            required property var modelData
                                            widget: section.widget
                                            label: modelData[0]
                                            field: modelData[1]
                                            minimum: modelData[2]
                                            maximum: modelData[3]
                                            unit: modelData[4]
                                        }
                                    }
                                }

                                SettingChoices {
                                    label: "COLORS"
                                    widget: section.widget
                                    field: "followMatugen"
                                    options: [["MATUGEN", true], ["CUSTOM", false]]
                                }

                                Repeater {
                                    model: [
                                        ["Text color (#RRGGBB)", "textColor"],
                                        ["Accent color (#RRGGBB)", "accentColor"],
                                        ["Background color (#RRGGBB)", "backgroundColor"],
                                        ["Border color (#RRGGBB)", "borderColor"]
                                    ].concat({
                                        date: [["Qt date format", "format"]],
                                        photo: [["Local image path", "source"]],
                                        visualizer: [["Foreground mask PNG path", "foregroundMask"]],
                                        fact: [["Heading", "heading"], ["Fact text", "body"], ["Credit", "credit"]],
                                        activity: [["Heading", "heading"]]
                                    }[section.widget] ?? [])
                                    delegate: RowLayout {
                                        id: fieldRow
                                        required property var modelData
                                        Layout.fillWidth: true
                                        visible: !fieldRow.modelData[1].endsWith("Color")
                                            || page.widgetState?.settings[section.widget]?.followMatugen === false
                                        LabelText { text: fieldRow.modelData[0]; Layout.preferredWidth: 230; wrapMode: Text.Wrap }
                                        Controls.TextField {
                                            Layout.fillWidth: true
                                            font.family: Theme.fontFamily; font.weight: Theme.fontWeight
                                            color: Theme.text
                                            text: page.widgetState?.settings[section.widget]?.[fieldRow.modelData[1]] ?? ""
                                            background: Rectangle { radius: Theme.radius; color: "transparent"; border.color: Theme.border }
                                            onEditingFinished: {
                                                const value = text.trim();
                                                if (!fieldRow.modelData[1].endsWith("Color") || !value || /^#[0-9a-fA-F]{6}$/.test(value))
                                                    page.widgetState?.update(section.widget, fieldRow.modelData[1], value);
                                            }
                                        }
                                    }
                                }

                                LabelText {
                                    visible: section.widget === "visualizer"
                                    Layout.fillWidth: true
                                    wrapMode: Text.WordWrap
                                    text: "Use a wallpaper-sized PNG with the foreground subject opaque and the rest transparent. Clear the path to remove the mask."
                                }

                                SettingChoices {
                                    visible: ["battery", "system", "media", "photo", "activity", "date"].includes(section.widget)
                                    label: "DISPLAY STYLE"
                                    widget: section.widget
                                    field: section.widget === "photo" ? "fit" : section.widget === "activity" ? "displayTitle" : "variant"
                                    options: ({
                                        battery: [["BAR", "bar"], ["RING", "ring"]],
                                        system: [["BARS", "bars"], ["DOT GRID", "dots"], ["VALUES", "values"]],
                                        date: [["BADGE", "badge"], ["STACKED", "stacked"], ["COMPACT", "compact"]],
                                        media: [["ROW", "row"], ["STACKED", "stacked"]],
                                        photo: [["CROP", "crop"], ["FIT", "fit"]],
                                        activity: [["WINDOW TITLE", true], ["APP NAME", false]]
                                    })[section.widget] ?? []
                                }

                                GridLayout {
                                    visible: section.widget === "visualizer"
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 14
                                    rowSpacing: 5
                                    SettingSlider { widget: "visualizer"; label: "BAR COUNT"; field: "bars"; minimum: 4; maximum: 512; unit: "" }
                                    SettingSlider { widget: "visualizer"; label: "BAR GAP"; field: "barGap"; maximum: 24; unit: " px" }
                                    SettingSlider { widget: "visualizer"; label: "CAPTURE RATE"; field: "frameRate"; minimum: 5; maximum: 90; unit: " FPS" }
                                    SettingSlider { widget: "visualizer"; label: "BAR OPACITY"; field: "barOpacity" }
                                    SettingSlider { widget: "visualizer"; label: "DECAY SMOOTHING"; field: "smoothing"; maximum: 85 }
                                }

                                SettingChoices {
                                    label: "WIDGET SHAPE"
                                    widget: section.widget
                                    field: "shape"
                                    options: ["media", "clock", "battery", "photo", "timer"].includes(section.widget)
                                        ? [["SQUARE", "square"], ["ROUNDED", "rounded"], ["PILL", "pill"], ["CIRCLE", "circle"]]
                                        : [["SQUARE", "square"], ["ROUNDED", "rounded"], ["PILL", "pill"]]
                                }

                                SettingChoices {
                                    visible: ["visualizer", "media", "lyrics"].includes(section.widget)
                                    label: "WHEN MEDIA ISN’T PLAYING"
                                    widget: section.widget
                                    field: "hideWhenIdle"
                                    options: [["SHOW", false], ["HIDE", true]]
                                }

                                SettingChoices {
                                    visible: section.widget === "visualizer"
                                    label: "BAR SHAPE"
                                    widget: "visualizer"
                                    field: "barStyle"
                                    options: [["FLAT", "flat"], ["ROUNDED", "round"]]
                                }

                                SettingChoices {
                                    visible: section.widget === "visualizer"
                                    label: "SPECTRUM STYLE"
                                    widget: "visualizer"
                                    field: "spectrumStyle"
                                    options: [["BARS", "bars"], ["DOTS", "dots"], ["LINE", "line"], ["CURVE", "curve"]]
                                }
                                SettingChoices {
                                    visible: section.widget === "visualizer"
                                    label: "SPECTRUM ALIGNMENT"
                                    widget: "visualizer"
                                    field: "spectrumAlignment"
                                    options: [["BOTTOM", "bottom"], ["CENTER", "center"], ["TOP", "top"]]
                                }
                                SettingChoices {
                                    visible: section.widget === "visualizer"
                                    label: "BAR FILL"
                                    widget: "visualizer"
                                    field: "spectrumFill"
                                    options: [["GRADIENT", "gradient"], ["SOLID ACCENT", "solid"]]
                                }
                                SettingSlider {
                                    visible: section.widget === "visualizer"
                                    widget: "visualizer"; label: "SENSITIVITY"; field: "gain"; minimum: 25; maximum: 250
                                }
                                SettingChoices {
                                    visible: section.widget === "visualizer"
                                    label: "IDLE BASELINE"
                                    widget: "visualizer"
                                    field: "idleBaseline"
                                    options: [["OFF", false], ["ON", true]]
                                }

                                SettingChoices {
                                    visible: section.widget === "media" && !section.circle
                                    label: "ALBUM ART"
                                    widget: "media"
                                    field: "artwork"
                                    options: [["SQUARE", "square"], ["ROUNDED", "rounded"], ["CIRCLE", "circle"], ["OFF", "off"]]
                                }

                                SettingChoices {
                                    visible: section.widget === "clock" && !section.circle
                                    label: "CLOCK DISPLAY"
                                    widget: "clock"
                                    field: "display"
                                    options: [["TIME + DATE", "timeDate"], ["TIME", "time"], ["DATE", "date"], ["ANALOG", "analog"]]
                                }

                                SettingChoices {
                                    visible: section.widget === "clock" && !section.circle
                                    label: "ALTERNATE CLOCK FACE"
                                    widget: "clock"
                                    field: "display"
                                    options: [["TILES", "tiles"], ["STACKED", "stacked"], ["TERMINAL", "terminal"], ["SPLIT HORIZONTAL", "split"], ["SPLIT VERTICAL", "tower"]]
                                }

                                SettingChoices {
                                    visible: section.widget === "clock" && !section.circle
                                        && ["timeDate", "time", "tiles", "stacked", "terminal", "split", "tower"].includes(page.widgetState?.settings.clock.display)
                                    label: "TIME FORMAT"
                                    widget: "clock"
                                    field: "hourFormat"
                                    options: [["12 HOUR", "12h"], ["24 HOUR", "24h"]]
                                }

                                SettingSlider {
                                    visible: section.widget === "lyrics"
                                    widget: "lyrics"
                                    label: "LYRIC SYNC OFFSET (+ SHOWS EARLIER)"
                                    field: "lyricsOffset"
                                    minimum: -2000
                                    maximum: 2000
                                    unit: " ms"
                                }

                                SettingChoices {
                                    visible: section.widget === "lyrics"
                                    label: "LYRICS VIEW"
                                    widget: "lyrics"
                                    field: "lyricsFocus"
                                    options: [["SURROUNDING LINES", false], ["CURRENT LINE", true]]
                                }

                                SettingChoices {
                                    visible: section.widget === "battery"
                                    label: "BATTERY METER"
                                    widget: "battery"
                                    field: "showMeter"
                                    options: [["OFF", false], ["ON", true]]
                                }

                                SettingChoices {
                                    visible: section.widget === "system"
                                    label: "SYSTEM READINGS"
                                    widget: "system"
                                    field: "metrics"
                                    options: [["CPU + RAM", "both"], ["CPU", "cpu"], ["RAM", "ram"]]
                                }

                                GridLayout {
                                    Layout.fillWidth: true
                                    columns: 2
                                    columnSpacing: 14
                                    rowSpacing: 5
                                    SettingSlider { widget: section.widget; label: "HORIZONTAL"; field: "x" }
                                    SettingSlider { widget: section.widget; label: "VERTICAL"; field: "y" }
                                    LabelText {
                                        color: Theme.accent2
                                        text: {
                                            const widget = page.widgetState?.settings[section.widget];
                                            if (!widget) return "";
                                            if (section.circle) return "Ø " + Math.round(Math.min(widget.width, widget.height)) + " px";
                                            return Math.round(widget.width) + " × " + Math.round(widget.height) + " px";
                                        }
                                    }
                                    SettingSlider {
                                        widget: section.widget
                                        label: section.widget === "clock" ? "CLOCK OPACITY" : "WIDGET OPACITY"
                                        field: "contentOpacity"
                                    }
                                    SettingSlider { widget: section.widget; label: "ACCENT GLOW"; field: "glow" }
                                    SettingSlider { visible: section.widget !== "media" || !section.circle; widget: section.widget; label: "BACKGROUND OPACITY"; field: "opacity" }
                                }
                            }
                        }
                    }
                }
            }
        }
        LabelText {
            text: page.widgetState?.saveError ?? ""
            visible: text.length > 0
            color: Theme.danger
        }
    }
}
