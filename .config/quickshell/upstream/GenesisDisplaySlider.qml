import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.Asura

Slider {
    id: gauge
    required property int cornerRadius
    Layout.fillWidth: true
    implicitHeight: 24
    leftPadding: 8
    rightPadding: 8

    background: Rectangle {
        x: gauge.leftPadding
        y: (gauge.height - height) / 2
        width: gauge.availableWidth
        height: 6
        radius: Math.min(height / 2, gauge.cornerRadius)
        color: Colors.cfg.surfaceContainerHigh
        opacity: gauge.enabled ? 1 : 0.55

        Rectangle {
            width: parent.width * gauge.visualPosition
            height: parent.height
            radius: parent.radius
            color: Colors.cfg.primary
        }
    }
    handle: Rectangle {
        x: gauge.leftPadding + gauge.visualPosition * gauge.availableWidth - width / 2
        y: (gauge.height - height) / 2
        width: 14
        height: 14
        radius: Math.min(width / 2, gauge.cornerRadius)
        color: Colors.cfg.primary
        opacity: gauge.enabled ? 1 : 0.55
    }
}
