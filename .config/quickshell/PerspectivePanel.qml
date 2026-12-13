// PerspectivePanel.qml
import QtQuick
Item {
    id: root

    default property alias content: contentContainer.data
    property bool open: false
    property real tiltStrength: Theme.tiltStrength
    property Item hoverArea: root
    property bool hoverTilt: !fadeOnly
    readonly property bool trackingTilt: open && hoverTilt && hovered
        && hoverArea.width > 0 && hoverArea.height > 0
    readonly property real parallaxX: trackingTilt
        ? Math.round((0.5 - pointerY / hoverArea.height) * tiltStrength * 4) / 4 : 0
    readonly property real parallaxY: trackingTilt
        ? Math.round((pointerX / hoverArea.width - 0.5) * tiltStrength * 4) / 4 : 0
    readonly property real pointerX: hover.point.position.x - (hoverArea === root ? 0 : hoverArea.x)
    readonly property real pointerY: hover.point.position.y - (hoverArea === root ? 0 : hoverArea.y)
    // An untransformed input region keeps hover coordinates stable while the card tilts.
    readonly property bool hovered: hover.hovered && pointerX >= 0 && pointerX <= hoverArea.width
        && pointerY >= 0 && pointerY <= hoverArea.height

    // ---- optional knobs; defaults keep the previous behaviour -------------
    property int fadeDuration: Theme.animMed
    property int popDuration: Theme.animSlow
    property int tiltDuration: Theme.animSlow
    property int popEasing: Easing.OutBack
    property bool fadeOnly: false
    property real closedScale: 0.88

    property bool cacheContent: false
    property bool prewarm: false

    opacity: open ? 1 : (prewarm ? 0.004 : 0)
    visible: opacity > 0.001

    // Cached texture only while it saves work (fade / pop / tilt / hover / prewarm).
    // At rest the card renders directly: no FBO pass, no extra texture, crisper text.
    readonly property bool needsLayer: cacheContent && visible && (
        prewarm || hover.hovered || opacity < 0.999
        || Math.abs(rotX.angle) > 0.05 || Math.abs(rotY.angle) > 0.05
        || scaleT.xScale < 0.999)

    layer.enabled: needsLayer
    layer.smooth: true

    Behavior on opacity {
        NumberAnimation { duration: root.fadeDuration; easing.type: Easing.OutCubic }
    }

    transform: [
        Rotation {
            id: rotX
            origin.x: root.width / 2
            origin.y: root.height / 2
            axis { x: 1; y: 0; z: 0 }
            angle: root.open ? root.parallaxX : (root.fadeOnly ? 0 : 20)

            Behavior on angle {
                NumberAnimation { duration: root.tiltDuration; easing.type: Easing.OutCubic }
            }
        },
        Rotation {
            id: rotY
            origin.x: root.width / 2
            origin.y: root.height / 2
            axis { x: 0; y: 1; z: 0 }
            angle: root.open ? root.parallaxY : (root.fadeOnly ? 0 : -16)

            Behavior on angle {
                NumberAnimation { duration: root.tiltDuration; easing.type: Easing.OutCubic }
            }
        },
        Scale {
            id: scaleT
            origin.x: root.width / 2
            origin.y: root.height / 2
            xScale: root.open || root.fadeOnly ? 1 : root.closedScale
            yScale: root.open || root.fadeOnly ? 1 : root.closedScale

            Behavior on xScale { NumberAnimation { duration: root.popDuration; easing.type: root.popEasing } }
            Behavior on yScale { NumberAnimation { duration: root.popDuration; easing.type: root.popEasing } }
        }
    ]

    HoverHandler {
        id: hover
        parent: root.hoverArea === root ? root : root.hoverArea.parent
        enabled: root.open
    }

    Item {
        id: contentContainer
        anchors.fill: parent
    }
}