import QtQuick
import "../services"

// Desktop: Thunderbird, like the waybar email module it replaces. Click to
// show or hide Thunderbird's scratchpad (`special:email`), or to start
// Thunderbird if it isn't running. The envelope sits on a blue pill while
// the scratchpad is showing, is white while Thunderbird runs, and grey when
// it doesn't. A badge counts unread messages in the inboxes. See
// services/Thunderbird.qml.
Item {
    id: root

    readonly property string iconFont: "NotoSans Nerd Font Propo"

    implicitWidth: Host.barHeight + 4
    implicitHeight: Host.barHeight

    // The scratchpad is showing.
    Rectangle {
        anchors.centerIn: parent
        width: envelope.implicitWidth + 18
        height: Host.barHeight - 10
        radius: height / 2
        visible: Thunderbird.shown
        color: mouse.pressed ? "#99ccff" : "#80bfff"
    }

    Text {
        id: envelope

        anchors.centerIn: parent
        text: String.fromCodePoint(Thunderbird.unread > 0 ? 0xF01EE : 0xF01F0)   // email / email-outline
        color: Thunderbird.shown ? "#202020" : Thunderbird.running ? "white" : "#555555"
        font.pixelSize: 18
        font.family: root.iconFont
    }

    // Unread messages.
    Rectangle {
        visible: Thunderbird.unread > 0
        x: envelope.x + envelope.width - width / 2
        y: envelope.y - 4
        width: Math.max(height, count.implicitWidth + 6)
        height: 14
        radius: 7
        color: "#80bfff"
        border.width: Thunderbird.shown ? 1 : 0
        border.color: "#202020"

        Text {
            id: count

            anchors.centerIn: parent
            text: Thunderbird.unread > 99 ? "99+" : Thunderbird.unread
            color: "#202020"
            font.pixelSize: 9
            font.bold: true
        }
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: Thunderbird.toggle()
    }
}
