import Quickshell
import QtQuick
import "../services"

Item {
    id: root

    implicitWidth: Host.barHeight
    implicitHeight: Host.barHeight

    Rectangle {
        anchors.fill: parent
        radius: height / 2

        color: mouseArea.containsPress ? Qt.rgba(1, 1, 1, 0.15) : "transparent"

        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent

            text: "󰄄"
            font.pixelSize: 18

            color: "white"
            opacity: mouseArea.containsPress? 1: 0.50

            Behavior on opacity {
                NumberAnimation {
                    duration: 100
                }
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true

            onClicked: Quickshell.execDetached(["screenshot"])
        }
    }
}
