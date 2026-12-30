import QtQuick
import QtQuick.Controls
import "../../services"

// A single-line text field (search, filter, name, form input). The popup it's
// in needs `keyboardFocus: true` for it to take keyboard input. Dimmed while
// disabled.
TextField {
    id: field

    implicitHeight: Style.controlHeight
    opacity: enabled ? 1 : 0.5
    leftPadding: Style.s(14)
    rightPadding: Style.s(14)
    hoverEnabled: Style.hover

    font.pixelSize: Style.compact ? 13 : 14
    color: "white"
    placeholderTextColor: "#777777"
    selectByMouse: true

    background: Rectangle {
        radius: Style.radius
        color: "#1c1c1c"
        border.width: 1
        border.color: field.activeFocus ? Style.accent : field.hovered ? "#4a4a4a" : "#333333"
    }
}
