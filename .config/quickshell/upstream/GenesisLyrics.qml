import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: root
    property var player
    property bool active: visible
    property bool sekai: false
    property bool focusMode: false
    property int timingOffset: 0
    property bool snapScroll: true
    property int displayedLine: -1
    required property color accent
    required property color ink
    property string typeface: "Monocraft"
    property string typefaceStyle: ""
    property int textSize: 24
    property int textWeight: sekai ? Font.Black : Font.DemiBold
    property string localText: ""
    property var lines: []
    property string status: ""
    readonly property string title: player?.trackTitle ?? ""
    readonly property string artist: player?.trackArtist ?? ""
    readonly property bool spotify: (player?.identity ?? "").toLowerCase().includes("spotify")
    readonly property string track: [player?.trackUniqueId ?? "", title, artist, player?.trackAlbum ?? ""].join("\n")
    property real time: 0
    property int current: -1
    property real highlightProgress: 1
    readonly property bool timed: lines.some(line => typeof line.start === "number")
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"
    clip: true

    function reload() {
        if (!active || localText || !spotify || !title || request.running) return;
        status = "Loading Spotify lyrics…";
        request.key = track;
        request.command = ["node", configHome + "/quickshell/upstream/spotify-lyrics.mjs", title, artist];
        request.running = true;
    }

    onTrackChanged: {
        if (!localText) lines = [];
        current = -1;
        time = 0;
        status = "";
        request.running = false;
        refresh.restart();
    }
    onActiveChanged: {
        if (!active) return;
        if (!lines.length) refresh.restart();
        else syncPosition(true);
    }
    onTimingOffsetChanged: if (active && timed) syncPosition(true)
    onCurrentChanged: {
        const target = current;
        const animate = !snapScroll && target >= 0 && Math.abs(target - displayedLine) === 1
            && displayedLine >= 0;
        scroll.stop();
        if (target >= 0) {
            Qt.callLater(() => {
                if (target !== root.current || target >= view.count) return;
                const before = view.contentY;
                view.forceLayout();
                view.positionViewAtIndex(target, ListView.Center);
                const after = view.contentY;
                if (animate && Math.abs(after - before) < view.height) {
                    view.contentY = before;
                    scroll.from = before;
                    scroll.to = after;
                    scroll.start();
                }
                root.displayedLine = target;
            });
        } else {
            displayedLine = -1;
            view.positionViewAtBeginning();
        }
        highlightMotion.stop();
        highlightProgress = animate ? 0 : 1;
        if (animate) highlightMotion.start();
    }
    onLocalTextChanged: loadLocalText()

    function loadLocalText() {
        if (localText) {
            lines = localText.split(/\r?\n/).map(line => {
                const match = line.match(/^\[(\d+):(\d+(?:\.\d+)?)\](.*)/);
                if (match) return { text: match[3].trim(), start: (Number(match[1]) * 60 + Number(match[2])) * 1000 };
                return { text: line.trim() };
            }).filter(line => line.text);
            syncPosition();
        } else {
            refresh.restart();
        }
    }

    Timer { id: refresh; interval: 120; onTriggered: root.reload() }

    NumberAnimation on highlightProgress {
        id: highlightMotion
        running: false
        from: 0
        to: 1
        duration: 220
        easing.type: Easing.OutCubic
    }

    NumberAnimation {
        id: scroll
        target: view
        property: "contentY"
        duration: 210
        easing.type: Easing.OutCubic
    }

    Process {
        id: request
        onExited: if (key !== root.track) refresh.restart()
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (request.key !== root.track || root.localText) return;
                try {
                    const response = JSON.parse(text);
                    root.lines = response.lines ?? [];
                    root.status = response.message ?? "";
                } catch (_) { root.status = "Lyrics unavailable."; }
                root.syncPosition(true);
            }
        }
    }

    function syncPosition(forceSnap = false) {
        const nextTime = (player?.position ?? 0) * 1000 + timingOffset;
        snapScroll = forceSnap || Math.abs(nextTime - time) > 220;
        time = nextTime;
        let index = -1;
        for (let i = 0; i < lines.length; ++i) {
            if (typeof lines[i].start === "number" && lines[i].start <= time) index = i;
        }
        current = index;
    }

    Connections {
        target: root.player ?? null
        function onPositionChanged() { if (root.active && root.timed) root.syncPosition(true); }
        function onPlaybackStateChanged() { if (root.active && root.timed) root.syncPosition(true); }
    }

    FrameAnimation {
        running: root.active && root.timed && (root.player?.isPlaying ?? false)
        onTriggered: root.syncPosition()
    }

    ListView {
        id: view
        anchors.fill: parent
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        visible: root.lines.length > 0
        model: root.lines
        spacing: 9
        interactive: !root.timed
        header: Item { width: 1; height: root.timed ? view.height / 2 : 0 }
        footer: Item { width: 1; height: root.timed ? view.height / 2 : 0 }

        delegate: Item {
            id: lyric
            required property int index
            required property var modelData
            readonly property bool selected: index === root.current
            readonly property bool bounceLetters: selected && base.lineCount === 1
                && (modelData.words?.some(word => typeof word.start === "number") ?? false)
            readonly property var letters: {
                if (!bounceLetters) return [];
                const result = [];
                const text = modelData.text;
                let cursor = 0;
                for (const word of modelData.words) {
                    if (typeof word.start !== "number") continue;
                    const token = word.text.trim();
                    const start = token ? text.indexOf(token, cursor) : -1;
                    if (start < 0) continue;
                    result.push({ text: token, prefix: text.slice(0, start), start: word.start, end: word.end });
                    cursor = start + token.length;
                }
                // Keep the normal renderer if the timed spans omit part of the line.
                return result.map(letter => letter.text).join("") === text.replace(/\s/g, "")
                    ? result : [];
            }
            width: view.width
            height: base.implicitHeight + 7
            opacity: !root.timed ? 1 : selected ? 1
                : root.focusMode ? 0 : index < root.current ? 0.32 : 0.48
            Behavior on opacity { NumberAnimation { duration: 170 } }

            Text {
                id: base
                visible: !lyric.letters.length
                x: 3
                width: parent.width - 6
                horizontalAlignment: Text.AlignHCenter
                text: lyric.modelData.text
                color: lyric.selected ? root.accent : root.ink
                font.family: root.typeface; font.styleName: root.typefaceStyle
                font.pixelSize: root.textSize
                font.weight: root.textWeight
                textFormat: Text.PlainText
                wrapMode: Text.Wrap
                style: root.sekai ? Text.Outline : Text.Normal
                styleColor: Qt.darker(root.accent, 3.2)
                transform: Translate { y: lyric.selected ? -(1 - root.highlightProgress) * 2 : 0 }
            }

            Repeater {
                model: lyric.letters
                Text {
                    required property var modelData
                    readonly property real elapsed: root.time - modelData.start
                    readonly property real phase: Math.max(0, Math.min(1, elapsed / 190))
                    readonly property real sweep: modelData.end > modelData.start
                        ? Math.max(0, Math.min(1, elapsed / (modelData.end - modelData.start)))
                        : elapsed >= 0 ? 1 : 0
                    x: base.x + (base.width - base.implicitWidth) / 2 + prefixMetrics.advanceWidth
                    y: base.y - Math.sin(Math.PI * phase) * Math.min(3, root.textSize * 0.11)
                    text: modelData.text
                    font: base.font
                    color: root.ink
                    style: base.style
                    styleColor: base.styleColor
                    textFormat: Text.PlainText
                    id: timedSpan
                    Item {
                        width: parent.implicitWidth * timedSpan.sweep
                        height: parent.height
                        clip: true
                        Text {
                            text: timedSpan.text
                            font: timedSpan.font
                            color: root.accent
                            style: timedSpan.style
                            styleColor: timedSpan.styleColor
                            textFormat: Text.PlainText
                        }
                    }
                    TextMetrics { id: prefixMetrics; font: base.font; text: modelData.prefix }
                }
            }
        }
    }

    Text {
        anchors.fill: parent
        visible: !view.visible
        verticalAlignment: Text.AlignVCenter
        horizontalAlignment: Text.AlignHCenter
        text: root.status || (root.spotify ? "Lyrics unavailable" : "Play a track in Spotify")
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        color: root.ink
        opacity: 0.7
        font.family: root.typeface; font.styleName: root.typefaceStyle
        font.pixelSize: Math.min(root.textSize, 16)
    }

    Component.onCompleted: {
        if (localText) loadLocalText();
        else if (active) refresh.restart();
    }
}
