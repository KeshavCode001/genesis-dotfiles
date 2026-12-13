import QtQuick
import QtQuick.Shapes

Item {
    id: root

    property real boost: 0
    property real iconOpacity: 1
    property real spinPhase: 0
    property real pulse: 0
    property var levels: []
    property bool showParticles: true
    readonly property real radius: width / 2

    implicitWidth: Theme.lock.holeSize
    implicitHeight: Theme.lock.holeSize

    FrameAnimation {
        running: root.visible && root.showParticles
        onTriggered: root.spinPhase += frameTime * (0.5 + 9 * root.boost + 4 * root.pulse) * 1.6
    }

    function rand(seed) {
        const x = Math.sin(seed * 12.9898 + 78.233) * 43758.5453;
        return x - Math.floor(x);
    }

    Shape {
        id: halo
        visible: root.showParticles

        readonly property real r: root.width * 1.6

        anchors.centerIn: parent
        width: r * 2
        height: r * 2
        z: -1
        opacity: Math.min(1, 0.65 + 0.7 * root.pulse)

        ShapePath {
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: halo.r
                centerY: halo.r
                centerRadius: halo.r
                focalX: halo.r
                focalY: halo.r
                GradientStop { position: 0.2; color: Qt.alpha(Colors.primary, 0.3) }
                GradientStop { position: 1; color: Qt.alpha(Colors.primary, 0) }
            }
            startX: 0
            startY: 0
            PathLine { x: halo.width; y: 0 }
            PathLine { x: halo.width; y: halo.height }
            PathLine { x: 0; y: halo.height }
            PathLine { x: 0; y: 0 }
        }
    }

    Repeater {
        model: root.showParticles ? Theme.lock.ringDots : 0

        Rectangle {
            id: dot

            required property int index

            readonly property real ring: 1.5 + root.rand(index + 1) * 1.9
            readonly property real startAngle: root.rand(index + 50) * Math.PI * 2
            readonly property real angularSpeed: 1 / Math.pow(ring, 1.5)
            readonly property real angle: startAngle + root.spinPhase * angularSpeed
            readonly property real unit: (((angle + Math.PI / 2) % (Math.PI * 2)) + Math.PI * 2) % (Math.PI * 2) / (Math.PI * 2) * 10
            readonly property int low: Math.floor(unit) % 10
            readonly property real mix: unit - Math.floor(unit)
            readonly property real level: root.levels.length === 10 ? root.levels[low] * (1 - mix) + root.levels[(low + 1) % 10] * mix : 0

            readonly property real depth: Math.sin(angle)
            readonly property real perspective: 1 / (1 - depth * Theme.lock.depthScale)
            readonly property real orbit: ring * root.radius * perspective * (1 + Theme.lock.pulseGain * root.pulse + 0.25 * level)
            readonly property real planeX: Math.cos(angle) * orbit
            readonly property real planeY: depth * orbit * Theme.lock.ringTilt

            width: (3 + 2.5 * root.pulse + 4 * level) * perspective
            height: width
            radius: width / 2
            x: root.width / 2 + planeX * 0.951 + planeY * 0.309 - width / 2
            y: root.height / 2 - planeX * 0.309 + planeY * 0.951 - height / 2
            z: depth >= 0 ? 2 : 0
            color: index % 3 === 0 ? Colors.tertiary : Colors.primary
            opacity: Math.min(1, 0.65 + depth * Theme.lock.depthOpacity / 2 + 0.2 * level)
        }
    }

    Shape {
        id: sphere
        anchors.fill: parent
        z: 1

        ShapePath {
            strokeWidth: Math.max(1, root.width * 0.007)
            strokeColor: Qt.alpha(Colors.primary, 0.56)
            fillGradient: RadialGradient {
                centerX: root.radius * 0.72
                centerY: root.radius * 0.58
                centerRadius: root.radius * 1.48
                focalX: root.radius * 0.60
                focalY: root.radius * 0.46
                GradientStop { position: 0; color: Qt.tint(Theme.lock.space, Qt.alpha(Colors.primary, 0.43)) }
                GradientStop { position: 0.42; color: Qt.tint(Theme.lock.space, Qt.alpha(Colors.primary, 0.16)) }
                GradientStop { position: 0.82; color: Theme.lock.space }
                GradientStop { position: 1; color: Qt.tint(Theme.lock.space, Qt.alpha(Colors.tertiary, 0.28)) }
            }
            PathSvg {
                path: `M 0 ${root.radius} A ${root.radius} ${root.radius} 0 1 0 ${root.width} ${root.radius} A ${root.radius} ${root.radius} 0 1 0 0 ${root.radius} Z`
            }
        }
    }

    Text {
        anchors.centerIn: parent
        text: "◆"
        font.family: Theme.font.icons
        font.pixelSize: root.width * 0.26
        color: Colors.textOnSurface
        opacity: root.iconOpacity
        z: 3
    }
}
