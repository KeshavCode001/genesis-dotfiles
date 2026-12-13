import QtQuick
import QtQuick.Shapes
import Qt5Compat.GraphicalEffects

// Based on the dashboard record in ASURA Linux.
Item {
    id: disc
    implicitWidth: 230
    implicitHeight: implicitWidth
    property url artwork
    property bool playing
    property var player
    property color accent
    property color surface
    property color labelSurface: surface
    property color foreground: "white"
    readonly property real unit: Math.min(width, height) / 230
    readonly property real duration: Math.max(0, player?.length ?? 0)
    readonly property real progress: duration > 0 ? Math.min(1, Math.max(0, (player?.position ?? 0) / duration)) : 0
    readonly property bool seekable: duration > 0 && (player?.canSeek ?? false)
    activeFocusOnTab: seekable
    Accessible.role: Accessible.Slider
    Accessible.name: "Playback position"

    function seek(fraction) {
        if (!seekable) return;
        player.position = Math.max(0, Math.min(1, fraction)) * duration;
        player.positionChanged();
    }

    Keys.onLeftPressed: if (seekable) seek(progress - 5 / duration)
    Keys.onRightPressed: if (seekable) seek(progress + 5 / duration)

    Shape {
        id: seekRing
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        readonly property real radius: 104 * disc.unit
        property real displayedProgress: disc.progress
        Behavior on displayedProgress {
            NumberAnimation { duration: 250; easing.type: Easing.OutQuad }
        }
        ShapePath {
            strokeColor: Qt.alpha(disc.foreground, 0.12)
            strokeWidth: seekArea.overRing || disc.activeFocus ? 8 : 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            Behavior on strokeWidth { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
            PathAngleArc {
                centerX: seekRing.width / 2
                centerY: seekRing.height / 2
                radiusX: seekRing.radius
                radiusY: radiusX
                startAngle: 0
                sweepAngle: 360
            }
        }
        ShapePath {
            strokeColor: seekRing.displayedProgress > 0 ? disc.accent : "transparent"
            strokeWidth: seekArea.overRing || disc.activeFocus ? 8 : 2
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            Behavior on strokeWidth { NumberAnimation { duration: 250; easing.type: Easing.OutQuad } }
            PathAngleArc {
                centerX: seekRing.width / 2
                centerY: seekRing.height / 2
                radiusX: seekRing.radius
                radiusY: radiusX
                startAngle: -90
                sweepAngle: seekRing.displayedProgress * 360
            }
        }
    }

    Rectangle {
        id: record
        anchors.centerIn: parent
        width: 200 * disc.unit
        height: width
        radius: width / 2
        color: disc.surface
        border.color: Qt.alpha(disc.accent, 0.3)
        Rectangle {
            anchors.centerIn: parent
            width: 180 * disc.unit
            height: width
            radius: width / 2
            color: "transparent"
            border.color: Qt.alpha(disc.foreground, 0.08)
        }
        Item {
            id: recordLabel
            anchors.centerIn: parent
            width: 140 * disc.unit
            height: width
            RotationAnimation on rotation {
                from: 0
                to: 360
                duration: 8000
                loops: Animation.Infinite
                running: disc.visible
                paused: !disc.playing || cover.status !== Image.Ready
            }
            Image {
                id: cover
                anchors.fill: parent
                source: disc.artwork
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            Rectangle {
                id: coverMask
                anchors.fill: parent
                radius: width / 2
                visible: false
            }
            OpacityMask {
                anchors.fill: parent
                source: cover
                maskSource: coverMask
                visible: cover.status === Image.Ready
            }
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: disc.labelSurface
                visible: cover.status !== Image.Ready
                Text {
                    anchors.centerIn: parent
                    text: "music_note"
                    color: disc.accent
                    font.family: "Material Symbols Rounded"
                    font.pixelSize: 32 * disc.unit
                }
            }
        }
        Rectangle {
            anchors.centerIn: parent
            width: 18 * disc.unit
            height: width
            radius: width / 2
            color: disc.surface
            border.color: disc.foreground
            border.width: 2
        }
    }

    MouseArea {
        id: seekArea
        anchors.fill: parent
        enabled: disc.seekable
        hoverEnabled: true
        readonly property bool overRing: containsMouse && onRing(mouseX, mouseY)
        cursorShape: overRing ? Qt.PointingHandCursor : Qt.ArrowCursor

        function onRing(x, y) {
            return Math.abs(Math.hypot(x - width / 2, y - height / 2) - seekRing.radius) <= 12 * disc.unit;
        }
        function seekAt(x, y) {
            const angle = Math.atan2(y - height / 2, x - width / 2);
            disc.seek(((angle + Math.PI / 2 + 2 * Math.PI) % (2 * Math.PI)) / (2 * Math.PI));
        }

        onPressed: mouse => {
            if (!onRing(mouse.x, mouse.y)) {
                mouse.accepted = false;
                return;
            }
            disc.forceActiveFocus();
            seekAt(mouse.x, mouse.y);
        }
        onPositionChanged: mouse => {
            if (pressed && onRing(mouse.x, mouse.y)) seekAt(mouse.x, mouse.y);
        }
    }

    Rectangle {
        id: toneArm
        anchors.top: parent.top
        anchors.right: parent.right
        anchors.topMargin: 14 * disc.unit
        width: 4 * disc.unit
        height: 82 * disc.unit
        radius: width / 2
        color: Qt.alpha(disc.foreground, 0.5)
        transformOrigin: Item.Top
        rotation: disc.playing ? 24 : 0
        Rectangle {
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
            width: 8 * disc.unit
            height: 10 * disc.unit
            radius: 2 * disc.unit
            color: disc.accent
        }
        Behavior on rotation {
            NumberAnimation { duration: 400; easing.type: Easing.OutBack }
        }
        Item {
            anchors.fill: parent
            anchors.leftMargin: -8
            anchors.rightMargin: -8
            TapHandler {
                enabled: disc.playing ? (disc.player?.canPause ?? false) : (disc.player?.canPlay ?? false)
                onTapped: disc.player.togglePlaying()
            }
        }
    }
}
