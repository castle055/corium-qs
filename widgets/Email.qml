import QtQuick
import "../services"

// Desktop: Thunderbird, like the waybar email module it replaces. Click to
// show or hide Thunderbird's scratchpad (`special:email`), or to start
// Thunderbird if it isn't running. While the scratchpad is showing the
// button gets the same dark background as an open popup button; the
// envelope is white while Thunderbird runs and grey when it doesn't. A
// badge counts unread messages in the inboxes. See services/Thunderbird.qml.
Item {
    id: root

    readonly property string iconFont: "NotoSans Nerd Font Propo"

    // Host.buttonPadding either side of the envelope, like the other bar
    // buttons.
    implicitWidth: envelope.implicitWidth + 2 * Host.buttonPadding
    implicitHeight: Host.barHeight

    // The scratchpad is showing: like BarPopupButton with its popup open.
    Rectangle {
        anchors.fill: parent
        visible: Thunderbird.shown
        color: "#222222"
    }

    Text {
        id: envelope
        textFormat: Text.PlainText

        anchors.centerIn: parent
        text: String.fromCodePoint(Thunderbird.unread > 0 ? 0xF01EE : 0xF01F0)   // email / email-outline
        color: Thunderbird.running ? "white" : "#555555"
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

        Text {
            id: count
            textFormat: Text.PlainText

            anchors.centerIn: parent
            text: Thunderbird.unread > 99 ? "99+" : Thunderbird.unread
            color: "#202020"
            font.pixelSize: 9
            font.bold: true
        }
    }

    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: Thunderbird.toggle()
    }
}
