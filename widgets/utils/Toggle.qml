import QtQuick
import "../../services"

// An on/off switch. It doesn't change `checked` itself: handle `toggled` and
// update whatever `checked` is bound to.
Rectangle {
    id: toggle

    property bool checked: false

    signal toggled()

    implicitWidth: Style.compact ? 36 : 52
    implicitHeight: Style.compact ? 20 : 30
    radius: height / 2
    opacity: enabled ? 1 : 0.4

    color: checked
           ? (mouse.containsMouse ? Style.accentPressed : Style.accent)
           : (mouse.containsMouse ? "#4a4a4a" : "#404040")

    Behavior on color {
        ColorAnimation { duration: 120 }
    }

    Rectangle {
        readonly property int inset: Style.compact ? 2 : 3

        width: toggle.height - 2 * inset
        height: width
        radius: width / 2
        y: inset
        x: toggle.checked ? toggle.width - width - inset : inset
        color: "white"

        Behavior on x {
            NumberAnimation { duration: 120 }
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: Style.hover
        cursorShape: Style.cursor
        onClicked: toggle.toggled()
    }
}
