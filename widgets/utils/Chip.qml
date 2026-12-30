import QtQuick
import "../../services"

// A button that can be shown as selected, for picking one of several options
// (filters, sort orders, presets).
Rectangle {
    id: chip

    property alias text: label.text
    property bool selected: false
    property int textSize: Style.compact ? 13 : 14
    // Background when not selected; lighter on cards that are already #1c1c1c.
    property color idleColor: "#1c1c1c"

    signal clicked()

    implicitWidth: Math.max(Style.s(64), label.implicitWidth + Style.s(24))
    implicitHeight: Style.controlHeight
    radius: Style.radius

    color: mouse.pressed ? "#404040"
         : selected ? "#203040"
         : mouse.containsMouse ? Style.hoverLight
         : idleColor
    border.width: selected ? 1 : 0
    border.color: Style.accent

    Text {
        id: label
        textFormat: Text.PlainText

        anchors.centerIn: parent
        color: chip.selected ? Style.accent : "white"
        font.pixelSize: chip.textSize
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: Style.hover
        cursorShape: Style.cursor
        onClicked: chip.clicked()
    }
}
