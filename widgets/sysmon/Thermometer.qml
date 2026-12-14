import QtQuick

// A thin tube filled from the bottom, like the system monitor's meters,
// standing on a round bulb. `value` is 0–1. Not animated: animations
// redraw the whole bar (see docs/architecture.md).
Item {
    id: thermometer

    property real value
    property color fillColor

    implicitWidth: 9
    implicitHeight: 22

    Rectangle {
        id: tube

        anchors.horizontalCenter: parent.horizontalCenter
        y: 0
        width: 5
        height: 17
        radius: 2.5
        color: "#333333"
        clip: true

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.max(parent.width, parent.height * thermometer.value)
            radius: 2.5
            color: thermometer.fillColor
        }
    }

    Rectangle {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        width: 9
        height: 9
        radius: 4.5
        color: thermometer.fillColor
    }
}
