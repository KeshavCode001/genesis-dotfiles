import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.Mpris
import Quickshell.Services.UPower
import "upstream"

Scope {
    id: root
    property bool editing: false
    readonly property var defaults: ({
        lyrics: { enabled: false, x: 50, y: 74, width: 475, height: 220, opacity: 62, shape: "rounded", hideWhenIdle: true },
        visualizer: { enabled: true, x: 50, y: 100, width: 390, height: 115, opacity: 30, shape: "rounded", bars: 10, barGap: 6, frameRate: 24, barOpacity: 100, hideWhenIdle: false, barStyle: "round", spectrumStyle: "bars", spectrumAlignment: "bottom", spectrumFill: "gradient", gain: 100, idleBaseline: false, smoothing: 0, foregroundMask: "" },
        clock: { enabled: false, x: 95, y: 5, width: 244, height: 106, opacity: 30, shape: "rounded", display: "timeDate", hourFormat: "24h" },
        media: { enabled: false, x: 5, y: 5, width: 310, height: 115, opacity: 30, shape: "rounded", artwork: "square", hideWhenIdle: false, variant: "row" },
        battery: { enabled: false, x: 95, y: 25, width: 210, height: 95, opacity: 30, shape: "rounded", showMeter: true, variant: "bar" },
        system: { enabled: false, x: 95, y: 45, width: 260, height: 125, opacity: 30, shape: "rounded", metrics: "both", variant: "bars" },
        date: { enabled: false, x: 68, y: 76, width: 270, height: 92, opacity: 35, shape: "pill", format: "dddd, MMMM yyyy", variant: "badge" },
        photo: { enabled: false, x: 68, y: 25, width: 180, height: 180, opacity: 30, shape: "rounded", source: "", fit: "crop" },
        timer: { enabled: false, x: 68, y: 51, width: 170, height: 170, opacity: 35, shape: "circle", minutes: 5 },
        fact: { enabled: false, x: 5, y: 76, width: 310, height: 130, opacity: 50, shape: "rounded", heading: "FUN FACT", body: "Sound travels faster through water than through air.", credit: "NOAA OCEAN SERVICE" },
        activity: { enabled: false, x: 94, y: 5, width: 290, height: 84, opacity: 35, shape: "rounded", heading: "ACTIVE WINDOW", displayTitle: true }
    })
    readonly property var appearanceDefaults: ({
        followMatugen: true, fontFamily: "", fontSize: 0, fontWeight: 400, textColor: "",
        accentColor: "", backgroundColor: "", borderColor: "", borderWidth: 1,
        cornerRadius: -1, padding: 12, meterWidth: 7, lyricsFocus: false, lyricsOffset: 0, glow: 0, contentOpacity: 100
    })
    property real timerEnd: 0
    property int timerSeconds: settings.timer.minutes * 60
    Timer {
        interval: 100
        repeat: true
        running: root.timerEnd > 0
        onTriggered: {
            root.timerSeconds = Math.max(0, Math.ceil((root.timerEnd - Date.now()) / 1000));
            if (!root.timerSeconds) root.timerEnd = 0;
        }
    }
    function withAppearance(widget) {
        return Object.assign({}, appearanceDefaults, defaults[widget]);
    }
    property var settings: {
        const result = {};
        for (const widget of Object.keys(defaults)) result[widget] = withAppearance(widget);
        return result;
    }
    property string saveError: ""
    property var levels: []
    readonly property bool mediaPlaying: Mpris.players.values.some(item => item.isPlaying)
    readonly property bool visualizerActive: settings.visualizer.enabled
        && (!settings.visualizer.hideWhenIdle || mediaPlaying)

    // Limit spectrum analysis independently of desktop animation timing.
    readonly property int requestedFrameRate: Math.min(90, settings.visualizer.frameRate)
    readonly property int captureBins: Math.min(512, Math.max(8, settings.visualizer.bars + settings.visualizer.bars % 2))
    onCaptureBinsChanged: frameRateDebounce.restart()

    onRequestedFrameRateChanged: frameRateDebounce.restart()

    readonly property bool mediaActive: settings.media.enabled
        && (!settings.media.hideWhenIdle || mediaPlaying)
    readonly property var choices: ({
        shape: ["square", "rounded", "pill", "circle"],
        barStyle: ["round", "flat"],
        artwork: ["square", "rounded", "circle", "off"],
        display: ["timeDate", "time", "date", "analog", "tiles", "stacked", "terminal", "split", "tower"],
        hourFormat: ["24h", "12h"],
        metrics: ["both", "cpu", "ram"]
    })
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"

    function update(widget, key, value) {
        updateFields(widget, { [key]: value });
    }

    function updateFields(widget, changes) {
        if (Object.keys(changes).every(key => settings[widget][key] === changes[key])) return;
        settings = Object.assign({}, settings, {
            [widget]: Object.assign({}, settings[widget], changes)
        });
        saveTimer.restart();
    }

    function reset(widget) {
        settings = Object.assign({}, settings, { [widget]: withAppearance(widget) });
        saveTimer.restart();
    }

    FileView {
        id: settingsFile
        path: root.configHome + "/quickshell/widgets.json"
        atomicWrites: true
        printErrors: false
        onLoaded: {
            try {
                const saved = JSON.parse(text());
                const next = {};
                for (const widget of Object.keys(root.defaults)) {
                    const base = root.defaults[widget];
                    const entry = saved?.[widget];
                    const oldScale = Number.isFinite(entry?.scale) ? Math.max(0.5, Math.min(1.8, entry.scale / 100)) : 1;
                    next[widget] = Object.assign({}, root.appearanceDefaults, {
                        enabled: typeof entry?.enabled === "boolean" ? entry.enabled : base.enabled,
                        x: Number.isFinite(entry?.x) ? Math.max(0, Math.min(100, entry.x)) : base.x,
                        y: Number.isFinite(entry?.y) ? Math.max(0, Math.min(100, entry.y)) : base.y,
                        width: Number.isFinite(entry?.width) ? Math.max(96, entry.width) : Math.round(base.width * oldScale),
                        height: Number.isFinite(entry?.height) ? Math.max(64, entry.height) : Math.round(base.height * oldScale),
                        opacity: Number.isFinite(entry?.opacity) ? Math.max(0, Math.min(100, entry.opacity)) : base.opacity,
                        shape: base.shape
                    });
                    for (const key of Object.keys(root.appearanceDefaults)) {
                        const fallback = root.appearanceDefaults[key];
                        if (typeof entry?.[key] === typeof fallback) next[widget][key] = entry[key];
                    }
                    for (const key of ["spectrumStyle", "spectrumFill", "foregroundMask", "smoothing", "gain", "idleBaseline", "variant", "format", "source", "fit", "minutes", "heading", "body", "credit", "displayTitle"]) {
                        if (key in base) next[widget][key] = typeof entry?.[key] === typeof base[key] ? entry[key] : base[key];
                    }
                    if (widget === "visualizer") {
                        const oldStyle = next[widget].spectrumStyle;
                        next[widget].spectrumAlignment = ["top", "center", "bottom"].includes(entry?.spectrumAlignment)
                            ? entry.spectrumAlignment : oldStyle === "top" ? "top"
                            : ["mirror", "centerLine"].includes(oldStyle) ? "center" : "bottom";
                        if (oldStyle === "mirror" || oldStyle === "top") next[widget].spectrumStyle = "bars";
                        if (oldStyle === "centerLine") next[widget].spectrumStyle = "curve";
                        if (oldStyle === "mirror" && !entry?.spectrumAlignment) next[widget].spectrumFill = "solid";
                        next[widget].bars = Number.isFinite(entry?.bars) ? Math.max(4, Math.min(512, Math.round(entry.bars))) : base.bars;
                        next[widget].frameRate = Number.isFinite(entry?.frameRate) ? Math.max(5, Math.min(90, Math.round(entry.frameRate))) : base.frameRate;
                        next[widget].barOpacity = Number.isFinite(entry?.barOpacity) ? Math.max(0, Math.min(100, Math.round(entry.barOpacity))) : base.barOpacity;
                        next[widget].barGap = Number.isFinite(entry?.barGap) ? Math.max(0, Math.min(24, Math.round(entry.barGap))) : base.barGap;
                    }
                    for (const key of Object.keys(base)) {
                        if (root.choices[key])
                            next[widget][key] = root.choices[key].includes(entry?.[key]) ? entry[key] : base[key];
                        else if (typeof base[key] === "boolean" && key !== "enabled")
                            next[widget][key] = typeof entry?.[key] === "boolean" ? entry[key] : base[key];
                    }
                }
                root.settings = next;
            } catch (error) {
                root.saveError = "Could not read widget settings";
            }
        }
        onSaved: root.saveError = ""
        onSaveFailed: root.saveError = "Could not save widget settings"
    }

    Timer {
        id: saveTimer
        interval: 180
        onTriggered: settingsFile.setText(JSON.stringify(root.settings, null, 2) + "\n")
    }

    Timer {
        id: frameRateDebounce
        interval: 220
    }

    Timer { id: captureRetry; interval: 1200 }

    Process {
        id: capture
        running: root.visualizerActive && !frameRateDebounce.running && !captureRetry.running
        command: ["python3", Quickshell.shellPath("desktop-cava.py"), String(root.requestedFrameRate), String(root.captureBins)]
        property string lastFrame: ""
        property bool stoppingForSettings: false
        onExited: (code, status) => {
            if (!stoppingForSettings && root.visualizerActive && !frameRateDebounce.running)
                captureRetry.restart();
        }
        stdout: SplitParser {
            onRead: line => {
                if (!line.length || (line === capture.lastFrame && !root.settings.visualizer.smoothing)) return;
                const fields = line.split(";");
                if (fields[fields.length - 1] === "") fields.pop();
                if (!fields.length) return;
                const values = new Array(fields.length);
                for (let index = 0; index < fields.length; ++index) {
                    const value = Number(fields[index]);
                    if (!Number.isFinite(value)) return;
                    const sample = Math.max(0, Math.min(1, value / 100));
                    const previous = root.levels[index] ?? sample;
                    const smoothing = Math.max(0, Math.min(0.85, root.settings.visualizer.smoothing / 100));
                    // Keep attacks sharp and smooth the decay between capture frames.
                    values[index] = sample >= previous || sample === 0
                        ? sample : sample + (previous - sample) * smoothing;
                }
                capture.lastFrame = line;
                root.levels = values;
            }
        }
        onRunningChanged: {
            if (running) {
                stoppingForSettings = false;
            } else {
                stoppingForSettings = frameRateDebounce.running;
                lastFrame = "";
                if (!stoppingForSettings) root.levels = [];
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }

    readonly property var player: Mpris.players.values.find(item => item.isPlaying) ?? Mpris.players.values[0] ?? null
    readonly property var battery: UPower.devices.values.find(item => item.isLaptopBattery && item.isPresent) ?? null

    StatsSubscription {
        active: root.settings.system.enabled
        keys: root.settings.system.metrics === "cpu" ? ["cpu"]
            : root.settings.system.metrics === "ram" ? ["mem"] : ["cpu", "mem"]
    }

    IpcHandler {
        target: "widgets"
        function edit(): void { root.editing = true }
        function done(): void { root.editing = false }
        function toggleEdit(): void { root.editing = !root.editing }
    }

    Variants {
        model: !Theme.terminalDesktopActive && (root.editing || root.visualizerActive || root.mediaActive
            || Object.keys(root.settings).some(key => !["visualizer", "media"].includes(key) && root.settings[key].enabled))
            ? Quickshell.screens : []

        PanelWindow {
            id: panel
            required property var modelData
            screen: modelData
            color: "transparent"
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            mask: Region {
                Region { item: root.editing && lyricsCard.visible ? lyricsCard : null }
                Region { item: root.editing && timeCard.visible ? timeCard : null }
                Region { item: root.editing && spectrum.visible ? spectrum : null }
                Region { item: root.editing && mediaCard.visible ? mediaCard : null }
                Region { item: !root.editing && mediaCard.visible && mediaControls.visible ? mediaControls : null }
                Region { item: root.editing && batteryCard.visible ? batteryCard : null }
                Region { item: root.editing && systemCard.visible ? systemCard : null }
                Region { item: root.editing && dateCard.visible ? dateCard : null }
                Region { item: root.editing && photoCard.visible ? photoCard : null }
                Region { item: timerCard.visible ? timerCard : null }
                Region { item: root.editing && factCard.visible ? factCard : null }
                Region { item: root.editing && activityCard.visible ? activityCard : null }
                Region { item: root.editing ? doneButton : null }
            }
            WlrLayershell.layer: root.editing ? WlrLayer.Overlay : WlrLayer.Bottom
            WlrLayershell.namespace: "43pr-desktop-widgets"

            readonly property real usableWidth: Math.max(1, width)
            readonly property real usableHeight: Math.max(1, height)

            component WidgetCard: Rectangle {
                id: card
                required property string widgetId
                readonly property var options: root.settings[widgetId]
                readonly property bool circular: options.shape === "circle"
                readonly property string typeface: Theme.fontFamily
                readonly property int weight: options.fontWeight ?? 400
                readonly property color ink: (!options.followMatugen && options.textColor) || Theme.text
                readonly property color accent: (!options.followMatugen && options.accentColor) || Theme.accentSolid
                readonly property color surface: Theme.alpha((!options.followMatugen && options.backgroundColor) || Theme._bgBase, options.opacity / 100)
                readonly property color outline: (!options.followMatugen && options.borderColor) || Theme.alpha(accent, options.opacity / 180)
                readonly property int outlineWidth: options.borderWidth ?? 1
                readonly property bool sekai: Theme.themeType === "sekai"
                readonly property int pad: options.padding ?? 12
                function size(defaultSize) { return options.fontSize || Math.round(defaultSize); }
                readonly property real diameter: Math.min(panel.usableWidth, panel.usableHeight, options.width, options.height)
                readonly property var original: root.defaults[widgetId]
                readonly property real widgetScale: Math.min(width / original.width, height / original.height)
                readonly property real minWidth: Math.min(96, panel.usableWidth)
                readonly property real minHeight: Math.min(64, panel.usableHeight)
                width: circular ? diameter : Math.min(panel.usableWidth, options.width)
                height: circular ? diameter : Math.min(panel.usableHeight, options.height)
                x: Math.round((panel.usableWidth - width) * options.x / 100)
                y: Math.round((panel.usableHeight - height) * options.y / 100)
                visible: options.enabled
                clip: true
                radius: Theme.themeVariant?.radius ?? (options.shape === "square" ? 0
                    : circular || options.shape === "pill" ? Math.min(width, height) / 2 : (options.cornerRadius ?? -1) < 0 ? Theme.panelRadius : options.cornerRadius)
                color: sekai && options.followMatugen ? Theme.alpha(Theme.bgCard, options.opacity / 100) : surface
                border.width: root.editing || (!sekai && options.opacity > 0) ? outlineWidth : 0
                border.color: root.editing ? Theme.accentSolid : outline
                opacity: root.editing || widgetId === "clock" ? 1 : options.contentOpacity / 100
                readonly property bool masked: widgetId === "visualizer" && !root.editing
                    && foreground.status === Image.Ready
                layer.enabled: masked || (options.glow > 0 && !root.editing)
                layer.effect: MultiEffect {
                    shadowEnabled: card.options.glow > 0
                    shadowColor: card.accent
                    shadowOpacity: card.options.glow / 100
                    shadowBlur: 0.8
                    shadowHorizontalOffset: 0
                    shadowVerticalOffset: 0
                    maskEnabled: card.masked
                    maskInverted: true
                    maskSource: foregroundMask
                    autoPaddingEnabled: !card.masked
                }
                Item {
                    id: foregroundMask
                    anchors.fill: parent
                    visible: false
                    clip: true
                    layer.enabled: card.masked

                    Image {
                        id: foreground
                        x: -card.x
                        y: -card.y
                        width: panel.usableWidth
                        height: panel.usableHeight
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        source: card.widgetId === "visualizer" && card.options.foregroundMask
                            ? ("file://" + encodeURI(card.options.foregroundMask)) : ""
                    }
                }


                function place(left, top, newWidth, newHeight) {
                    const travelX = panel.usableWidth - newWidth;
                    const travelY = panel.usableHeight - newHeight;
                    const position = {
                        x: travelX > 0 ? 100 * Math.max(0, Math.min(travelX, left)) / travelX : options.x,
                        y: travelY > 0 ? 100 * Math.max(0, Math.min(travelY, top)) / travelY : options.y
                    };
                    if (newWidth !== width) position.width = newWidth;
                    if (newHeight !== height) position.height = newHeight;
                    root.updateFields(widgetId, position);
                }

                MouseArea {
                    id: mover
                    anchors.fill: parent
                    enabled: root.editing
                    z: 10
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property point origin
                    property real startX
                    property real startY
                    onPressed: mouse => {
                        origin = mapToItem(panel.contentItem, mouse.x, mouse.y);
                        startX = card.x;
                        startY = card.y;
                    }
                    onPositionChanged: mouse => {
                        if (!pressed) return;
                        const point = mapToItem(panel.contentItem, mouse.x, mouse.y);
                        card.place(startX + point.x - origin.x, startY + point.y - origin.y, card.width, card.height);
                    }
                }

                Repeater {
                    model: root.editing ? [0, 1, 2, 3] : []
                    MouseArea {
                        id: grip
                        required property int modelData
                        readonly property bool leftEdge: modelData % 2 === 0
                        readonly property bool topEdge: modelData < 2
                        x: leftEdge ? 0 : card.width - width
                        y: topEdge ? 0 : card.height - height
                        width: 22
                        height: 22
                        z: 11
                        cursorShape: leftEdge === topEdge ? Qt.SizeFDiagCursor : Qt.SizeBDiagCursor
                        property point origin
                        property rect startRect
                        onPressed: mouse => {
                            origin = mapToItem(panel.contentItem, mouse.x, mouse.y);
                            startRect = Qt.rect(card.x, card.y, card.width, card.height);
                        }
                        onPositionChanged: mouse => {
                            if (!pressed) return;
                            const point = mapToItem(panel.contentItem, mouse.x, mouse.y);
                            const dx = Math.round(point.x - origin.x);
                            const dy = Math.round(point.y - origin.y);
                            const right = startRect.x + startRect.width;
                            const bottom = startRect.y + startRect.height;
                            if (card.circular) {
                                const horizontal = leftEdge ? -dx : dx;
                                const vertical = topEdge ? -dy : dy;
                                const delta = Math.abs(horizontal) >= Math.abs(vertical) ? horizontal : vertical;
                                const limitX = leftEdge ? right : panel.usableWidth - startRect.x;
                                const limitY = topEdge ? bottom : panel.usableHeight - startRect.y;
                                const limit = Math.min(limitX, limitY);
                                const size = Math.max(Math.min(card.minWidth, limit), Math.min(limit, startRect.width + delta));
                                card.place(leftEdge ? right - size : startRect.x, topEdge ? bottom - size : startRect.y, size, size);
                                return;
                            }
                            const left = leftEdge ? Math.max(0, Math.min(right - card.minWidth, startRect.x + dx)) : startRect.x;
                            const top = topEdge ? Math.max(0, Math.min(bottom - card.minHeight, startRect.y + dy)) : startRect.y;
                            const endX = leftEdge ? right : Math.max(left + card.minWidth, Math.min(panel.usableWidth, right + dx));
                            const endY = topEdge ? bottom : Math.max(top + card.minHeight, Math.min(panel.usableHeight, bottom + dy));
                            card.place(left, top, endX - left, endY - top);
                        }
                        Rectangle {
                            anchors.centerIn: parent
                            width: 8
                            height: width
                            radius: 2
                            color: Theme.accentSolid
                        }
                    }
                }
            }

            Rectangle {
                id: doneButton
                visible: root.editing
                anchors.horizontalCenter: parent.horizontalCenter
                y: 70
                width: doneText.implicitWidth + 32
                height: 34
                radius: Theme.radius
                color: Theme.bgCard
                border.color: Theme.accentSolid
                z: 100

                Text {
                    id: doneText
                    anchors.centerIn: parent
                    text: "DONE EDITING"
                    color: Theme.accentSolid
                    font.family: Theme.fontFamily
                    font.pixelSize: Theme.textSizeBody
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.editing = false
                }
            }

            WidgetCard {
                id: timeCard
                widgetId: "clock"
                readonly property string displayMode: circular ? "analog"
                    : sekai && options.display === "timeDate" ? "tiles" : options.display
                readonly property string formattedTime: Qt.formatTime(clock.date, options.hourFormat === "12h" ? "h:mm AP" : "hh:mm")

                Item {
                    anchors.fill: parent
                    opacity: timeCard.options.contentOpacity / 100
                    layer.enabled: opacity > 0 && opacity < 1

                    Column {
                        anchors.centerIn: parent
                        visible: !["analog", "tiles", "stacked", "terminal", "split", "tower"].includes(timeCard.displayMode)
                        spacing: 5
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: timeCard.displayMode !== "date"
                            text: Qt.formatTime(clock.date, timeCard.options.hourFormat === "12h" ? "h:mm AP" : "hh:mm")
                            color: timeCard.accent
                            font.family: timeCard.typeface
                            font.weight: timeCard.weight
                            font.pixelSize: timeCard.size((timeCard.options.hourFormat === "12h" ? 33 : 45) * timeCard.widgetScale)
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: timeCard.displayMode !== "time"
                            text: Qt.formatDate(clock.date, "ddd, MMM d")
                            color: timeCard.ink
                            font.family: timeCard.typeface
                            font.weight: timeCard.weight
                            font.pixelSize: timeCard.size((timeCard.displayMode === "date" ? 25 : 15) * timeCard.widgetScale)
                        }
                    }
                    Item {
                        id: splitFace
                        anchors.fill: parent
                        anchors.margins: Math.min(3, timeCard.pad)
                        visible: ["split", "tower"].includes(timeCard.displayMode)
                        readonly property bool vertical: timeCard.displayMode === "tower"
                        readonly property string hours: Qt.formatTime(clock.date,
                            timeCard.options.hourFormat === "12h" ? "hh AP" : "HH").slice(0, 2)
                        readonly property string minutes: Qt.formatTime(clock.date, "mm")
                        readonly property font numeralFont: Qt.font({
                            family: "Google Sans Flex",
                            weight: timeCard.weight === 400 ? Font.Black : timeCard.weight,
                            pixelSize: 100
                        })
                        readonly property real fit: Math.max(0.01, Math.min(
                            width / (vertical ? 109 : 252),
                            height / (vertical ? 151 : 81)))

                        Repeater {
                            model: splitFace.vertical
                                ? [splitFace.hours[0], splitFace.hours[1], splitFace.minutes[0], splitFace.minutes[1]]
                                : [splitFace.hours[0], splitFace.hours[1], ":", splitFace.minutes[0], splitFace.minutes[1]]

                            Item {
                                id: slot
                                required property string modelData
                                required property int index
                                readonly property bool dimmed: index === 0 || index === (splitFace.vertical ? 3 : 4)
                                readonly property var centers: [29, 82, 126, 170, 223]
                                width: 60 * splitFace.fit
                                height: 78 * splitFace.fit
                                x: splitFace.width / 2 + ((splitFace.vertical
                                    ? (index % 2 === 0 ? -26.5 : 26.5) : centers[index] - 126) * splitFace.fit) - width / 2
                                y: splitFace.height / 2 + (splitFace.vertical
                                    ? (index < 2 ? -36 : 36) * splitFace.fit : 0) - height / 2
                                z: dimmed ? 0 : 1

                                TextMetrics {
                                    id: glyph
                                    text: slot.modelData
                                    font: numeral.font
                                }
                                Text {
                                    id: numeral
                                    x: (slot.width - glyph.tightBoundingRect.width) / 2 - glyph.tightBoundingRect.x
                                    y: (slot.height - glyph.tightBoundingRect.height) / 2 - glyph.tightBoundingRect.y - baselineOffset
                                    text: slot.modelData
                                    font.family: splitFace.numeralFont.family
                                    font.weight: splitFace.numeralFont.weight
                                    font.pixelSize: Math.max(1, Math.floor(100 * splitFace.fit))
                                    color: slot.dimmed ? Qt.tint(timeCard.accent,
                                        Qt.alpha(Theme._bgBase, 0.70)) : timeCard.accent
                                }
                            }
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        visible: ["tiles", "stacked", "terminal"].includes(timeCard.displayMode)
                        spacing: 5
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: timeCard.displayMode === "tiles"
                            spacing: 6
                            Repeater {
                                model: timeCard.sekai
                                    ? Qt.formatTime(clock.date, timeCard.options.hourFormat === "12h" ? "hhmm" : "HHmm").split("")
                                    : timeCard.formattedTime.split(":")
                                Rectangle {
                                    required property string modelData
                                    width: digit.implicitWidth + 12
                                    height: digit.implicitHeight + 8
                                    radius: Math.min(6, timeCard.radius)
                                    color: timeCard.sekai ? Qt.tint(Theme.bgCard, Qt.alpha(timeCard.accent, 0.23))
                                                          : Qt.alpha(timeCard.accent, 0.15)
                                    GenesisKeycap {
                                        anchors.fill: parent
                                        visible: timeCard.sekai
                                        accent: timeCard.accent
                                        secondary: Theme.accent2
                                        radius: parent.radius
                                        stroke: 1
                                        depth: 3
                                    }
                                    Text {
                                        id: digit
                                        anchors.centerIn: parent
                                        text: modelData
                                        color: timeCard.accent
                                        font.family: timeCard.typeface
                                        font.weight: timeCard.weight
                                        font.pixelSize: timeCard.size(Math.min(34, timeCard.width / 9))
                                    }
                                    Rectangle { visible: !timeCard.sekai; anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 1; color: Qt.alpha(timeCard.accent, 0.22) }
                                }
                            }
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: timeCard.displayMode !== "tiles"
                            text: timeCard.displayMode === "stacked" ? timeCard.formattedTime.replace(":", "\n") : "> " + timeCard.formattedTime
                            color: timeCard.accent
                            font.family: timeCard.typeface
                            font.weight: timeCard.weight
                            font.pixelSize: timeCard.size(Math.min(30, timeCard.height / (timeCard.displayMode === "stacked" ? 3 : 2)))
                            horizontalAlignment: Text.AlignHCenter
                        }
                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: Qt.formatDate(clock.date, "ddd, MMM d")
                            color: timeCard.ink
                            font.family: timeCard.typeface
                            font.pixelSize: 12
                        }
                    }
                    Rectangle {
                        id: dial
                        visible: timeCard.displayMode === "analog"
                        anchors.centerIn: parent
                        width: Math.max(1, Math.min(parent.width, parent.height) - (timeCard.circular ? 6 : 16))
                        height: width
                        radius: width / 2
                        color: "transparent"
                        border.color: timeCard.accent

                        Repeater {
                            model: 12
                            Rectangle {
                                required property int index
                                readonly property real angle: index * Math.PI / 6
                                width: index % 3 === 0 ? 4 : 2
                                height: width
                                radius: width / 2
                                color: timeCard.accent
                                x: dial.width / 2 + Math.sin(angle) * dial.width * 0.40 - width / 2
                                y: dial.height / 2 - Math.cos(angle) * dial.height * 0.40 - height / 2
                            }
                        }

                        Repeater {
                            model: [clock.date.getHours() * 30 + clock.date.getMinutes() / 2, clock.date.getMinutes() * 6]
                            Rectangle {
                                required property int index
                                required property real modelData
                                width: index === 0 ? 3 : 2
                                height: dial.height * (index === 0 ? 0.25 : 0.36)
                                x: (dial.width - width) / 2
                                y: dial.height / 2 - height
                                transformOrigin: Item.Bottom
                                rotation: modelData
                                radius: width / 2
                                color: timeCard.accent
                            }
                        }
                    }

                }
            }

            WidgetCard {
                id: lyricsCard
                widgetId: "lyrics"
                visible: options.enabled && (root.editing || !options.hideWhenIdle || root.mediaPlaying)

                GenesisLyrics {
                    anchors.fill: parent
                    anchors.margins: lyricsCard.pad + (lyricsCard.sekai ? Theme.panelStroke : 0)
                    active: lyricsCard.visible
                    player: Mpris.players.values.find(item =>
                        item.identity.toLowerCase().includes("spotify")) ?? root.player
                    sekai: lyricsCard.sekai
                    accent: lyricsCard.accent
                    ink: lyricsCard.ink
                    typeface: lyricsCard.typeface
                    textSize: lyricsCard.size(Math.max(14, 28 * lyricsCard.widgetScale))
                    focusMode: lyricsCard.options.lyricsFocus
                    timingOffset: lyricsCard.options.lyricsOffset
                    textWeight: lyricsCard.options.fontWeight === 400
                        ? (sekai ? Font.Black : Font.DemiBold) : lyricsCard.weight
                }
            }

            WidgetCard {
                id: spectrum
                widgetId: "visualizer"
                visible: options.enabled && (root.visualizerActive || root.editing)
                color: sekai ? "transparent" : surface
                border.width: sekai ? 0 : (root.editing || options.opacity > 0 ? outlineWidth : 0)

                Item {
                    anchors.fill: parent
                    anchors.margins: spectrum.pad
                    anchors.bottomMargin: spectrum.y + spectrum.height >= panel.height
                        && spectrum.options.spectrumAlignment === "bottom" ? 0 : spectrum.pad

                    Canvas {
                        id: bars
                        width: parent.width
                        height: Math.min(parent.height, 320)
                        readonly property real verticalScale: height > 0 ? parent.height / height : 1
                        transform: Scale { yScale: bars.verticalScale }
                        renderStrategy: Canvas.Threaded
                        opacity: spectrum.options.barOpacity / 100
                        readonly property int barCount: spectrum.options.bars
                        readonly property real gap: Math.min(spectrum.options.barGap, width / (2 * barCount))
                        readonly property bool roundBars: spectrum.options.barStyle === "round"
                        readonly property var levels: root.levels
                        readonly property color topColor: spectrum.accent
                        readonly property color bottomColor: Theme.alpha(Theme.accent2, 0.55)
                        readonly property bool frameBars: spectrum.sekai
                        readonly property color barOutline: Theme.alpha(Theme.accent2, 0.68)
                        onFrameBarsChanged: requestPaint()
                        onBarOutlineChanged: requestPaint()

                        readonly property string displayStyle: spectrum.options.spectrumStyle ?? "bars"
                        readonly property real gain: (spectrum.options.gain ?? 100) / 100
                        readonly property bool showBaseline: spectrum.options.idleBaseline ?? false
                        readonly property string alignment: spectrum.options.spectrumAlignment
                        onAlignmentChanged: requestPaint()
                        onDisplayStyleChanged: requestPaint()
                        onGainChanged: requestPaint()
                        onShowBaselineChanged: requestPaint()

                        onBarCountChanged: requestPaint()
                        onGapChanged: requestPaint()
                        onRoundBarsChanged: requestPaint()
                        onLevelsChanged: if (!audioPaint.running) audioPaint.start()
                        Timer {
                            id: audioPaint
                            interval: Math.max(16, Math.round(1000 / root.requestedFrameRate))
                            onTriggered: bars.requestPaint()
                        }
                        onTopColorChanged: requestPaint()
                        onBottomColorChanged: requestPaint()
                        onWidthChanged: requestPaint()
                        onHeightChanged: requestPaint()
                        readonly property bool solidFill: spectrum.options.spectrumFill === "solid"
                        onSolidFillChanged: requestPaint()

                        onPaint: {
                            const ctx = getContext("2d");
                            ctx.clearRect(0, 0, width, height);
                            if (height <= 0 || width <= 0) return;
                            const barWidth = (width - (barCount - 1) * gap) / barCount;
                            const fill = ctx.createLinearGradient(0, 0, 0, height);
                            fill.addColorStop(0, topColor);
                            fill.addColorStop(1, bottomColor);
                            ctx.fillStyle = solidFill ? topColor : fill;
                            ctx.beginPath();
                            const smooth = displayStyle === "curve";
                            const trace = displayStyle === "line" || smooth;
                            const centered = alignment === "center";
                            const fromTop = alignment === "top";
                            const baselineY = centered ? height / 2 : fromTop ? 1 : height - 1;
                            const points = [];
                            ctx.lineJoin = "round";
                            ctx.strokeStyle = topColor;
                            ctx.lineWidth = 2;

                            for (let index = 0; index < barCount; ++index) {
                                const start = Math.floor(index * levels.length / barCount);
                                const end = Math.floor((index + 1) * levels.length / barCount);
                                let level = levels[start] ?? 0;
                                for (let bin = start + 1; bin < end; ++bin)
                                    level = Math.max(level, levels[bin]);
                                const fraction = Math.max(0, Math.min(1, level * gain));
                                const x = index * (barWidth + gap);
                                const minimum = showBaseline || root.editing ? 2 : 0;
                                const barHeight = Math.max(minimum, height * fraction);
                                if (trace) {
                                    points.push([x + barWidth / 2, barHeight]);
                                    continue;
                                }
                                if (barHeight <= 0) continue;
                                const y = centered ? (height - barHeight) / 2
                                    : fromTop ? 0 : height - barHeight;
                                if (displayStyle === "dots") {
                                    const step = Math.max(4, Math.min(10, barWidth + 2));
                                    const count = Math.max(1, Math.floor(barHeight / step));
                                    const span = (count - 1) * step + step / 2;
                                    const startY = centered ? (height - span) / 2 : fromTop ? 0 : height - span;
                                    for (let dot = 0; dot < count; ++dot)
                                        ctx.rect(x, startY + dot * step, barWidth, step / 2);
                                    continue;
                                }
                                const r = roundBars ? Math.min(barWidth / 2, barHeight / 2, 5) : 0;
                                if (r === 0) {
                                    const left = Math.round(x);
                                    const top = Math.round(y);
                                    ctx.rect(left, top, Math.max(1, Math.round(x + barWidth) - left),
                                             Math.max(1, Math.round(y + barHeight) - top));
                                } else {
                                    ctx.roundedRect(x, y, barWidth, barHeight, r, r);
                                }
                            }
                            if (trace) {
                                if (!showBaseline && !root.editing && !points.some(point => point[1] > 0))
                                    return;
                                for (const sign of centered ? [-1, 1] : [fromTop ? 1 : -1]) {
                                    const amplitude = centered ? 0.5 : 1;
                                    ctx.moveTo(points[0][0], baselineY + sign * amplitude * points[0][1]);
                                    for (let i = 1; i < points.length; ++i) {
                                        const previous = points[i - 1];
                                        const point = points[i];
                                        if (smooth)
                                            ctx.quadraticCurveTo(previous[0], baselineY + sign * amplitude * previous[1],
                                                (previous[0] + point[0]) / 2, baselineY + sign * amplitude * (previous[1] + point[1]) / 2);
                                        else
                                            ctx.lineTo(point[0], baselineY + sign * amplitude * point[1]);
                                    }
                                    const last = points[points.length - 1];
                                    ctx.lineTo(last[0], baselineY + sign * amplitude * last[1]);
                                }
                            }
                            if (trace) {
                                ctx.stroke();
                            } else {
                                ctx.fill();
                                if (frameBars) {
                                    ctx.strokeStyle = barOutline;
                                    ctx.lineWidth = Math.min(1, barWidth / 3);
                                    ctx.stroke();
                                }
                            }
                        }
                    }
                }
            }
            WidgetCard {
                id: mediaCard
                widgetId: "media"
                color: circular ? "transparent" : sekai && options.followMatugen
                    ? Theme.alpha(Theme.bgCard, options.opacity / 100) : surface
                border.width: root.editing || (!sekai && (circular || options.opacity > 0)) ? outlineWidth : 0
                border.color: root.editing ? Theme.accentSolid : circular ? ((!options.followMatugen && options.borderColor) || accent) : outline
                visible: options.enabled && (root.mediaActive || root.editing)

                Grid {
                    columns: mediaCard.options.variant === "stacked" && !mediaCard.circular ? 1 : 2
                    anchors.fill: parent
                    anchors.margins: mediaCard.circular ? mediaCard.border.width : mediaCard.pad
                    spacing: 8

                    Item {
                        id: cover
                        width: mediaCard.circular ? parent.width : parent.columns === 1 ? Math.min(parent.height * 0.55, parent.width) : Math.min(parent.height, parent.width / 4)
                        height: width
                        visible: mediaCard.circular || (mediaCard.options.artwork !== "off" && artwork.status === Image.Ready)

                        Image {
                            id: artwork
                            anchors.fill: parent
                            source: !mediaCard.circular && mediaCard.options.artwork === "off" ? "" : root.player?.trackArtUrl ?? ""
                            sourceSize: Qt.size(width, height)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                            layer.enabled: cover.visible && (mediaCard.circular || mediaCard.options.artwork !== "square")
                            layer.effect: MultiEffect {
                                maskEnabled: true
                                maskSource: artMask
                                autoPaddingEnabled: false
                            }
                        }
                        Rectangle {
                            id: artMask
                            anchors.fill: parent
                            radius: mediaCard.circular || mediaCard.options.artwork === "circle" ? width / 2 : Math.min(10, width / 5)
                            visible: false
                            layer.enabled: artwork.layer.enabled
                        }
                    }

                    Column {
                        visible: !mediaCard.circular
                        width: parent.width - (parent.columns > 1 && cover.visible ? cover.width + parent.spacing : 0)
                        spacing: 5
                        Text {
                            font.family: mediaCard.typeface
                        font.weight: mediaCard.weight
                            elide: Text.ElideRight
                            width: parent.width
                            text: root.player?.trackTitle || "No media playing"
                            color: mediaCard.accent
                            font.pixelSize: mediaCard.size(Math.max(12, 19 * mediaCard.widgetScale))
                        }
                        Text {
                            font.family: mediaCard.typeface
                        font.weight: mediaCard.weight
                            elide: Text.ElideRight
                            color: mediaCard.ink
                            width: parent.width
                            visible: text.length > 0
                            text: root.player?.trackArtist ?? ""
                            font.pixelSize: mediaCard.size(Math.max(9, 12 * mediaCard.widgetScale))
                        }
                        Row {
                            id: mediaControls
                            visible: !mediaCard.circular && root.player !== null
                                && (mediaCard.options.variant === "stacked" || (mediaCard.sekai && mediaCard.height >= 105))
                            spacing: 8
                            Repeater {
                                model: ["⏮", root.player?.isPlaying ? "⏸" : "▶", "⏭"]
                                delegate: Rectangle {
                                    required property string modelData
                                    required property int index
                                    width: 32
                                    height: 26
                                    radius: Math.min(6, mediaCard.radius)
                                    color: Qt.alpha(mediaCard.accent, 0.18)
                                    scale: mediaButton.pressed ? 0.91 : 1
                                    Behavior on scale { NumberAnimation { duration: 130; easing.type: Easing.OutCubic } }
                                    GenesisKeycap {
                                        anchors.fill: parent
                                        visible: mediaCard.sekai
                                        radius: parent.radius
                                        accent: mediaCard.accent
                                        secondary: Theme.accent2
                                        stroke: 1
                                        depth: mediaButton.pressed ? 1 : 3
                                    }
                                    Text { anchors.centerIn: parent; text: modelData; color: mediaCard.accent }
                                    MouseArea {
                                        id: mediaButton
                                        anchors.fill: parent
                                        onClicked: {
                                            if (index === 0) root.player?.previous();
                                            else if (index === 1) root.player?.togglePlaying();
                                            else root.player?.next();
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            WidgetCard {
                id: batteryCard
                widgetId: "battery"

                DesktopWidgetRing {
                    visible: batteryCard.options.variant === "ring" && batteryCard.options.showMeter
                    anchors.fill: parent
                    anchors.margins: batteryCard.pad
                    progress: root.battery?.percentage ?? 0
                    ink: batteryCard.accent
                    stroke: batteryCard.options.meterWidth ?? 7
                }

                Column {
                    anchors.centerIn: parent
                    width: Math.max(1, parent.width - 2 * batteryCard.pad)
                    spacing: 6

                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        color: batteryCard.ink
                        font.family: batteryCard.typeface
                        font.weight: batteryCard.weight
                        font.pixelSize: batteryCard.size(Math.max(10, Math.min(30, 16 * batteryCard.widgetScale)))
                        text: {
                            if (!root.battery) return "No battery detected";
                            const status = root.battery.state === UPowerDeviceState.Charging ? "Charging" : "Battery";
                            return status + "  " + Math.round(root.battery.percentage * 100) + "%";
                        }
                    }
                    Rectangle {
                        visible: root.battery !== null && batteryCard.options.showMeter && batteryCard.options.variant !== "ring"
                        width: parent.width
                        height: 4
                        radius: 2
                        color: Theme.alpha(Theme.accentSolid, 0.17)
                        Rectangle {
                            width: parent.width * (root.battery?.percentage ?? 0)
                            height: parent.height
                            radius: 2
                            color: batteryCard.accent
                        }
                    }
                }
            }

            WidgetCard {
                id: dateCard
                widgetId: "date"
                Grid {
                    anchors.centerIn: parent
                    columns: dateCard.options.variant === "stacked" ? 1 : 2
                    spacing: dateCard.options.variant === "stacked" ? 3 : dateCard.pad
                    Text {
                        visible: dateCard.options.variant !== "compact"
                        text: Qt.formatDate(clock.date, "dd")
                        color: dateCard.accent
                        font.family: dateCard.typeface
                        font.weight: dateCard.weight
                        font.pixelSize: dateCard.size(32)
                    }
                    Text {
                        text: Qt.formatDate(clock.date, dateCard.options.variant === "compact" ? "ddd, d MMM" : dateCard.options.format)
                        color: dateCard.ink
                        font.family: dateCard.typeface
                        font.weight: dateCard.weight
                        font.pixelSize: dateCard.size(13)
                    }
                }
            }

            WidgetCard {
                id: photoCard
                widgetId: "photo"
                Item {
                    anchors.fill: parent
                    anchors.margins: photoCard.options.padding ?? 0
                    layer.enabled: photoCard.radius > 0
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: photoMask; autoPaddingEnabled: false }
                    Rectangle { id: photoMask; anchors.fill: parent; radius: photoCard.radius; visible: false; layer.enabled: true }
                    Image {
                        id: photo
                        anchors.fill: parent
                        source: photoCard.options.source.startsWith("/") ? "file://" + photoCard.options.source : photoCard.options.source
                        asynchronous: true
                        sourceSize: Qt.size(width, height)
                        fillMode: photoCard.options.fit === "fit" ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                    }
                    Text { anchors.centerIn: parent; visible: photo.status !== Image.Ready; text: "Set an image path"; color: photoCard.ink; font.family: photoCard.typeface; font.weight: photoCard.weight; font.pixelSize: photoCard.size(13) }
                }
            }

            WidgetCard {
                id: timerCard
                widgetId: "timer"
                DesktopWidgetRing {
                    anchors.fill: parent
                    anchors.margins: timerCard.pad
                    ink: timerCard.accent
                    stroke: timerCard.options.meterWidth ?? 7
                    progress: root.timerSeconds / Math.max(1, timerCard.options.minutes * 60)
                }
                Column {
                    anchors.centerIn: parent
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "TIMER"; color: timerCard.accent; font.family: timerCard.typeface; font.weight: timerCard.weight; font.pixelSize: timerCard.size(11) }
                    Text {
                        text: String(Math.floor(root.timerSeconds / 60)).padStart(2, "0") + ":" + String(root.timerSeconds % 60).padStart(2, "0")
                        color: timerCard.ink
                        font.family: timerCard.typeface
                        font.weight: timerCard.weight
                        font.pixelSize: timerCard.size(27)
                    }
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: root.timerEnd ? "RUNNING" : "CLICK TO START"; color: timerCard.ink; font.family: timerCard.typeface; font.weight: timerCard.weight; font.pixelSize: timerCard.size(9) }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: !root.editing
                    onClicked: {
                        if (root.timerEnd) root.timerEnd = 0;
                        else {
                            root.timerSeconds = timerCard.options.minutes * 60;
                            root.timerEnd = Date.now() + root.timerSeconds * 1000;
                        }
                    }
                }
            }

            WidgetCard {
                id: factCard
                widgetId: "fact"
                Column {
                    anchors.fill: parent
                    anchors.margins: factCard.pad
                    spacing: 8
                    Text { text: factCard.options.heading; color: factCard.accent; font.family: factCard.typeface; font.weight: factCard.weight; font.pixelSize: factCard.size(11) }
                    Text { width: parent.width; wrapMode: Text.Wrap; text: factCard.options.body; color: factCard.ink; font.family: factCard.typeface; font.weight: factCard.weight; font.pixelSize: factCard.size(14) }
                    Text { text: factCard.options.credit; color: factCard.accent; font.family: factCard.typeface; font.weight: factCard.weight; font.pixelSize: factCard.size(10) }
                }
            }

            WidgetCard {
                id: activityCard
                widgetId: "activity"
                Column {
                    anchors.centerIn: parent
                    width: parent.width - 2 * activityCard.pad
                    spacing: 6
                    Text { text: activityCard.options.heading; color: activityCard.accent; font.family: activityCard.typeface; font.weight: activityCard.weight; font.pixelSize: activityCard.size(11) }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: (activityCard.options.displayTitle ? Hyprland.activeToplevel?.title : Hyprland.activeToplevel?.appId) || "No active window"
                        color: activityCard.ink
                        font.family: activityCard.typeface
                        font.weight: activityCard.weight
                        font.pixelSize: activityCard.size(15)
                    }
                }
            }

            WidgetCard {
                id: systemCard
                widgetId: "system"

                Column {
                    anchors.centerIn: parent
                    width: Math.max(1, parent.width - 2 * systemCard.pad)
                    spacing: Math.min(12, systemCard.height / 12)

                    Repeater {
                        model: [
                            { id: "cpu", label: "CPU", amount: SystemStats.cpuUsage },
                            { id: "ram", label: "RAM", amount: SystemStats.memPercent }
                        ].filter(metric => systemCard.options.metrics === "both" || systemCard.options.metrics === metric.id)

                        Column {
                            id: meter
                            required property var modelData
                            width: parent.width
                            spacing: 4

                            Text {
                                width: parent.width
                                elide: Text.ElideRight
                                color: systemCard.ink
                                font.family: systemCard.typeface
                                font.weight: systemCard.weight
                                font.pixelSize: systemCard.size(Math.max(9, Math.min(22, 14 * systemCard.widgetScale)))
                                text: meter.modelData.label + "  " + Math.round(meter.modelData.amount) + "%";
                            }
                            Grid {
                                visible: systemCard.options.variant === "dots"
                                columns: 10
                                spacing: 3
                                Repeater {
                                    model: 20
                                    Rectangle {
                                        required property int index
                                        width: Math.max(2, Math.min(9, (meter.width - 27) / 10))
                                        height: width
                                        radius: width / 2
                                        color: index < Math.round(meter.modelData.amount / 5) ? systemCard.accent : Qt.alpha(systemCard.accent, 0.2)
                                    }
                                }
                            }
                            Rectangle {
                                visible: systemCard.options.variant === "bars"
                                width: parent.width
                                height: 4
                                radius: 2
                                color: Theme.alpha(Theme.accentSolid, 0.17)
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(100, meter.modelData.amount)) / 100
                                    height: parent.height
                                    radius: 2
                                    color: systemCard.accent
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
