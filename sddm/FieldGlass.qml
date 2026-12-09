import QtQuick
import QtQuick.Effects

Rectangle {
    id: glass
    required property Item wallpaper
    required property color tint
    color: "transparent"

    ShaderEffectSource {
        id: wallpaperCrop
        visible: false
        sourceItem: glass.wallpaper
        sourceRect: {
            // Read the layout coordinates so the crop follows form realignment.
            let item = glass;
            let x = 0;
            let y = 0;
            while (item) {
                x += item.x;
                y += item.y;
                item = item.parent;
            }
            item = glass.wallpaper;
            while (item) {
                x -= item.x;
                y -= item.y;
                item = item.parent;
            }
            return Qt.rect(x + 2, y + 2, Math.max(1, glass.width - 4), Math.max(1, glass.height - 4));
        }
        textureSize: Qt.size(Math.max(1, Math.ceil(glass.width / 2)), Math.max(1, Math.ceil(glass.height / 2)))
    }

    MultiEffect {
        anchors.fill: parent
        anchors.margins: 2
        source: wallpaperCrop
        blurEnabled: true
        blurMax: 24
        blur: 0.8
        autoPaddingEnabled: false
        maskEnabled: true
        maskSource: roundedMask
    }

    Rectangle {
        id: roundedMask
        anchors.fill: parent
        anchors.margins: 2
        radius: Math.max(0, glass.radius - 2)
        color: "white"
        visible: false
        layer.enabled: true
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 2
        radius: roundedMask.radius
        color: Qt.rgba(glass.tint.r, glass.tint.g, glass.tint.b, 0.45)
    }
}
