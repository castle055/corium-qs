import QtQuick
import "../../services"

// An InputField whose text is hidden, with an eye button to show it.
InputField {
    id: field

    property bool revealed: false

    echoMode: revealed ? TextInput.Normal : TextInput.Password
    rightPadding: Style.s(44)

    Text {
        textFormat: Text.PlainText
        anchors.right: parent.right
        anchors.rightMargin: Style.s(14)
        anchors.verticalCenter: parent.verticalCenter

        text: String.fromCodePoint(field.revealed ? 0xF0209 : 0xF0208)
        color: eyeMouse.containsMouse ? "white" : "#aaaaaa"
        font.pixelSize: Style.iconSize

        MouseArea {
            id: eyeMouse

            anchors.fill: parent
            anchors.margins: -10
            hoverEnabled: Style.hover
            cursorShape: Style.cursor
            onClicked: field.revealed = !field.revealed
        }
    }
}
