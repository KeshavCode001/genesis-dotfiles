import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland

Scope {
    id: root

    property bool gameFocused: false
    readonly property bool active: Theme.trailEnabled && !gameFocused && !Theme.terminalDesktopActive

    Component.onCompleted: focusedWindow.running = true
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["activewindow", "activewindowv2", "fullscreen"].includes(event.name))
                focusRefresh.restart()
        }
    }

    Timer {
        id: focusRefresh
        interval: 35
        onTriggered: focusedWindow.running = true
    }

    Process {
        id: focusedWindow
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const client = JSON.parse(text)
                    const gameClass = /steam_app_|gamescope|org\.vinegarhq\.sober|minecraft|prismlauncher|sklauncher|cs2|hl2|wine.*game/i
                    root.gameFocused = Number(client.fullscreen ?? 0) > 0
                        || gameClass.test(client.class ?? "") || gameClass.test(client.initialClass ?? "")
                } catch (error) {
                    console.warn("Could not read active window for cursor effects", error)
                }
            }
        }
    }
    property var points: []          // { x, y, t } in global layout coordinates
    property var stamps: []
    readonly property int sampleCount: 40

    property point velocity: Qt.point(0, 0)
    function onCursor(line) {
        const m = line.match(/(-?\d+(?:\.\d+)?)\s*,\s*(-?\d+(?:\.\d+)?)/)
        if (!m) return
        const point = { x: Number(m[1]), y: Number(m[2]), t: Date.now() }
        const previous = points[points.length - 1]
        if (previous) {
            const elapsed = Math.max(6, point.t - previous.t)
            const dx = point.x - previous.x, dy = point.y - previous.y
            if (elapsed > 100) {
                points = []
                velocity = Qt.point(0, 0)
            } else {
                const weight = 1 - Math.exp(-elapsed / 20)
                velocity = Qt.point(velocity.x + (dx / elapsed - velocity.x) * weight,
                                    velocity.y + (dy / elapsed - velocity.y) * weight)
            }
        }
        points.push(point)
        frame.running = true
    }

    onActiveChanged: if (!active) { points = []; velocity = Qt.point(0, 0); frame.running = false; stamps = [] }

    // Only prints when the position changed, and polls slowly while the cursor is still.
    Process {
        running: root.active
        command: ["python3", "-u", "-c", `
import os
import socket
import time

path = os.path.join(os.environ["XDG_RUNTIME_DIR"], "hypr",
                    os.environ["HYPRLAND_INSTANCE_SIGNATURE"], ".socket.sock")
previous = ""
still = 0
while True:
    started = time.monotonic()
    try:
        with socket.socket(socket.AF_UNIX) as client:
            client.settimeout(0.1)
            client.connect(path)
            client.sendall(b"/cursorpos")
            position = client.recv(128).decode().strip()
        if position and position != previous:
            if still > 8 and previous:
                print(previous)
            print(position)
            previous, still = position, 0
        else:
            still += 1
    except OSError:
        time.sleep(0.1)
    interval = 0.025 if still > 8 else 0.006
    time.sleep(max(0, interval - (time.monotonic() - started)))
`]
        stdout: SplitParser {
            onRead: data => root.onCursor(data)
        }
    }

    FrameAnimation {
        id: frame
        onTriggered: {
            const life = Theme.trailLength * 1000
            const now = Date.now()
            while (root.points.length > 1 && now - root.points[1].t > life)
                root.points.shift()
            if (root.points.length === 1 && now - root.points[0].t > life)
                root.points.shift()
            root.updateStamps(now)
            if (root.points.length === 0) {
                root.velocity = Qt.point(0, 0)
                running = false
            }
        }
    }

    FileView {
        id: cursorArtwork
        path: Qt.resolvedUrl("imgs/cursor-blur.svg")
    }

    readonly property string blurSprite: {
        const color = Theme.accentSolid
        const hex = [color.r, color.g, color.b].map(channel =>
            Math.round(channel * 255).toString(16).padStart(2, "0")).join("")
        const svg = cursorArtwork.text()
        return svg ? "data:image/svg+xml;base64," + Qt.btoa(svg.replace(/#010203/g, "#" + hex)) : ""
    }

    function updateStamps(now) {
        const pts = points
        const n = pts.length
        if (n < 2) { stamps = []; return }
        const head = pts[n - 1]

        const dx = root.velocity.x, dy = root.velocity.y
        const speed = Math.hypot(dx, dy)
        const amount = Math.min(1, Math.max(0, (speed - 0.12) / 0.75))
        const remaining = Math.max(0, 1 - (now - head.t) / 100)
        const blur = amount * amount * (3 - 2 * amount) * remaining * remaining
        if (blur <= 0) { stamps = []; return }

        const lead = Math.min(14, speed * Math.min(8, now - head.t))
        const tip = { x: head.x + dx / speed * lead, y: head.y + dy / speed * lead }
        const length = Math.min(112, speed * 32) * Math.sqrt(remaining)
        if (length < 1) { stamps = []; return }
        const samples = sampleCount
        const step = length / samples

        // Sample along the recent pointer path, including between sparse updates.
        let index = n
        let walked = 0
        const next = []
        for (let offset = step / 2; offset < length && index > 0; offset += step) {
            let from = index === n ? tip : pts[index], to = pts[index - 1]
            let segment = Math.hypot(to.x - from.x, to.y - from.y)
            while (index > 1 && walked + segment < offset) {
                walked += segment
                index--
                from = pts[index]
                to = pts[index - 1]
                segment = Math.hypot(to.x - from.x, to.y - from.y)
            }
            if (segment === 0 || walked + segment < offset) break
            const along = (offset - walked) / segment
            const fraction = offset / length
            next.push({
                x: from.x + (to.x - from.x) * along,
                y: from.y + (to.y - from.y) * along,
                alpha: blur * 9 / samples * (1 - fraction) ** 2
            })
        }
        stamps = next
    }

    Variants {
        model: root.active ? Quickshell.screens : []

        PanelWindow {
            id: win
            required property var modelData
            screen: modelData

            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "cursortrail"
            color: "transparent"
            mask: Region {}          // empty input region = clicks pass through

            readonly property real cursorSize: Number(Quickshell.env("HYPRCURSOR_SIZE")) || 22

            Repeater {
                model: root.sampleCount
                delegate: Image {
                    required property int index
                    readonly property var stamp: root.stamps[index]
                    source: root.blurSprite
                    width: win.cursorSize
                    height: width
                    x: (stamp?.x ?? 0) - win.screen.x - width * 0.19
                    y: (stamp?.y ?? 0) - win.screen.y - height * 0.06
                    opacity: stamp?.alpha ?? 0
                    visible: opacity > 0 && x < win.width && y < win.height
                             && x + width > 0 && y + height > 0
                }
            }
        }
    }
}
