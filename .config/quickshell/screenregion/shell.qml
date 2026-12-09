import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

ShellRoot {
    id: root
    property color accent: "#b8caca"
    property color backdrop: "#161b1b"
    property bool finishing: false

    FileView {
        path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache")
              + "/43pr/quickshell-theme.json"
        printErrors: false
        onLoaded: {
            const palette = JSON.parse(text());
            if (palette.accent) root.accent = palette.accent;
            if (palette.bg) root.backdrop = palette.bg;
        }
    }

    Process { id: result; onExited: Qt.quit() }

    function finish(geometry) {
        if (finishing) return;
        finishing = true;
        if (!geometry) {
            Qt.quit();
            return;
        }
        result.command = ["sh", "-c", 'printf "%s\\n" "$2" > "$1"', "screenregion",
                          Quickshell.env("SCREEN_REGION_RESULT"), geometry];
        result.running = true;
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: overlay
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            visible: !root.finishing
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "43pr-screenregion"
            WlrLayershell.keyboardFocus: screen.name === (Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name)
                                         ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            MouseArea {
                id: selection
                anchors.fill: parent
                focus: true
                cursorShape: Qt.CrossCursor
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property point start: Qt.point(0, 0)
                readonly property int endX: Math.round(Math.max(0, Math.min(width, mouseX)))
                readonly property int endY: Math.round(Math.max(0, Math.min(height, mouseY)))
                readonly property int regionLeft: Math.min(start.x, endX)
                readonly property int regionTop: Math.min(start.y, endY)
                readonly property int regionRight: Math.max(start.x, endX)
                readonly property int regionBottom: Math.max(start.y, endY)
                readonly property bool dragging: pressed && regionRight > regionLeft && regionBottom > regionTop
                Keys.onEscapePressed: root.finish("")
                onPressed: mouse => {
                    if (mouse.button === Qt.RightButton) root.finish("");
                    else start = Qt.point(Math.round(mouse.x), Math.round(mouse.y));
                }
                onReleased: {
                    const w = regionRight - regionLeft;
                    const h = regionBottom - regionTop;
                    root.finish(w > 0 && h > 0
                        ? `${overlay.screen.x + regionLeft},${overlay.screen.y + regionTop} ${w}x${h}` : "");
                }
                onDraggingChanged: {
                    if (dragging) {
                        guides.previousX = endX;
                        guides.previousY = endY;
                        guides.bow = Qt.point(0, 0);
                        guides.velocity = Qt.point(0, 0);
                        guides.revealGuides.restart();
                    }
                    else guides.revealGuides.stop();
                    guides.requestPaint();
                }
                onMouseXChanged: if (pressed) guides.requestPaint()
                onMouseYChanged: if (pressed) guides.requestPaint()

                Canvas {
                    id: guides
                    anchors.fill: parent
                    readonly property color tint: root.accent
                    readonly property color shade: Qt.alpha(root.backdrop, 0.38 * dimProgress)
                    readonly property real scaleUnit: Math.max(0.85, Math.min(width, height) / 1000)
                    property real dimProgress: 0
                    property real guideProgress: 0
                    property alias revealGuides: guideAnimation
                    property real previousX: 0
                    property real previousY: 0
                    property point bow: Qt.point(0, 0)
                    property point velocity: Qt.point(0, 0)
                    onGuideProgressChanged: requestPaint()
                    onTintChanged: requestPaint()
                    onShadeChanged: requestPaint()
                    onAvailableChanged: if (available) requestPaint()

                    NumberAnimation {
                        target: guides; property: "dimProgress"
                        from: 0; to: 1; duration: 150
                        easing.type: Easing.OutCubic
                        running: true
                    }
                    NumberAnimation {
                        id: guideAnimation
                        target: guides; property: "guideProgress"
                        from: 0; to: 1; duration: 260
                        easing.type: Easing.OutBack
                    }

                    FrameAnimation {
                        running: selection.dragging
                        onTriggered: {
                            const dt = Math.min(frameTime, 0.025);
                            const damping = Math.exp(-9 * dt);
                            const dx = selection.endX - guides.previousX;
                            const dy = selection.endY - guides.previousY;
                            guides.previousX = selection.endX;
                            guides.previousY = selection.endY;
                            const vx = (guides.velocity.x - 135 * guides.bow.x * dt - dx * 8) * damping;
                            const vy = (guides.velocity.y - 135 * guides.bow.y * dt - dy * 8) * damping;
                            guides.velocity = Qt.point(vx, vy);
                            guides.bow = Qt.point(guides.bow.x + vx * dt, guides.bow.y + vy * dt);
                            guides.requestPaint();
                        }
                    }

                    onPaint: {
                        const ctx = getContext("2d");
                        ctx.clearRect(0, 0, width, height);
                        ctx.fillStyle = shade;
                        ctx.fillRect(0, 0, width, height);
                        if (!selection.dragging) return;

                        const x = selection.regionLeft;
                        const y = selection.regionTop;
                        const right = selection.regionRight;
                        const bottom = selection.regionBottom;
                        ctx.clearRect(x, y, right - x, bottom - y);
                        ctx.strokeStyle = tint;
                        ctx.fillStyle = tint;
                        ctx.lineWidth = 2.3 * scaleUnit;
                        ctx.lineCap = "round";
                        ctx.lineJoin = "round";
                        ctx.strokeRect(x, y, right - x, bottom - y);
                        const progress = Math.min(1, guideProgress);
                        for (const [sx, sy, ex, ey] of [
                            [x, y, 0, 0], [right, y, width, 0],
                            [x, bottom, 0, height], [right, bottom, width, height]
                        ]) {
                            const dx = (ex - sx) * progress;
                            const dy = (ey - sy) * progress;
                            ctx.beginPath();
                            ctx.moveTo(sx, sy);
                            ctx.bezierCurveTo(sx + dx * 0.42 + bow.x, sy + bow.y,
                                sx + dx * 0.77 + bow.x * 0.45,
                                sy + dy * 0.63 + bow.y * 0.45, sx + dx, sy + dy);
                            ctx.stroke();
                            if (guideProgress > 0) {
                                ctx.beginPath();
                                ctx.arc(sx, sy, 8 * scaleUnit * guideProgress, 0, Math.PI * 2);
                                ctx.fill();
                            }
                        }
                    }
                }
            }
        }
    }
}
