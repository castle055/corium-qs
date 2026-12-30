import QtQuick
import "../../services"

// A labelled button: finger-sized on the tablet, compact on the desktop (see
// Style). `primary` fills it with the accent colour; `danger` makes it red,
// for destructive actions.
Rectangle {
    id: button

    property alias text: label.text
    property bool primary: false
    property bool danger: false

    signal clicked()

    readonly property bool hovered: mouse.containsMouse

    implicitWidth: Math.max(Style.s(96), label.implicitWidth + Style.s(24))
    implicitHeight: Style.controlHeight
    radius: Style.radius
    opacity: enabled ? 1 : 0.4

    color: mouse.pressed
           ? (danger ? "#5a2020" : primary ? Style.accentPressed : "#404040")
           : hovered
             ? (danger ? "#4a1e1e" : primary ? Style.accentPressed : Style.hoverLight)
             : (danger ? "#3a1a1a" : primary ? Style.accent : "#303030")

    Behavior on color {
        enabled: Style.hover
        ColorAnimation { duration: 90 }
    }

    Text {
        id: label
        textFormat: Text.PlainText

        anchors.centerIn: parent
        color: button.danger ? "#ff7777" : button.primary ? "#202020" : "white"
        font.pixelSize: Style.compact ? 13 : 14
        font.family: "NotoSans Nerd Font Propo"
        font.bold: true
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: Style.hover
        cursorShape: Style.cursor
        onClicked: button.clicked()
    }
}
