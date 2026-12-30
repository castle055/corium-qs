import QtQuick
import "../../services"

// A round, borderless button showing a single glyph.
Rectangle {
    id: button

    property alias text: label.text
    property int textSize: Style.s(20)

    signal clicked()

    implicitWidth: Style.iconButtonSize
    implicitHeight: Style.iconButtonSize
    radius: width / 2
    opacity: enabled ? 1 : 0.4

    color: mouse.pressed ? "#404040" : mouse.containsMouse ? Style.hoverLight : "transparent"

    Text {
        id: label
        textFormat: Text.PlainText

        anchors.centerIn: parent
        color: "white"
        font.pixelSize: button.textSize
        font.family: "NotoSans Nerd Font Propo"
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: Style.hover
        cursorShape: Style.cursor
        onClicked: button.clicked()
    }
}
