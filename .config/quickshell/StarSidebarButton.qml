import QtQuick
import QtQuick.Controls

Button {
        id: control
        font.family: Theme.fontFamily
        font.pixelSize: 15
        padding: 9
        palette.buttonText: control.checked ? Theme.accentSolid : Theme.text
        background: Rectangle {
            radius: Theme.radius
            color: Qt.alpha(Theme.accentSolid, control.checked || control.hovered ? 0.19 : 0.07)
        }
    }
