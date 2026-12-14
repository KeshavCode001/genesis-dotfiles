import QtQuick
import QtQuick.Controls
import qs.Asura

Button {
    id: control
    property real fillOpacity: -1
    property bool selected: false
    required property int cornerRadius
    font.family: GenesisTypography.family; font.styleName: GenesisTypography.styleName
    horizontalPadding: 11
    implicitHeight: 30
    contentItem: Text {
        text: control.text
        font: control.font
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        color: control.selected ? Colors.cfg.on_primary : Colors.cfg.text
        opacity: control.enabled ? 1 : 0.42
    }
    background: Rectangle {
        radius: control.cornerRadius
        readonly property color fill: control.selected ? Colors.cfg.primary
            : control.hovered ? Colors.cfg.surfaceContainerHigh : Colors.cfg.surfaceContainer
        color: control.fillOpacity < 0 ? fill : Qt.alpha(fill, control.fillOpacity)
        border.width: 1
        border.color: Qt.alpha(Colors.cfg.primary, control.activeFocus ? 1 : 0.35)
    }
}
