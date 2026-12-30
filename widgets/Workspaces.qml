import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../services"

Row {
    id: root

    // Workspaces firstId … firstId + count - 1.
    property int firstId: 1
    property int count: 5
    property int cellWidth: 40

    spacing: 0

    // Scroll through the open workspaces.
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: (event) => {
            const step = event.angleDelta.y < 0 ? "e+1" : "e-1"
            Hyprland.dispatch("hl.dsp.focus({ workspace = \"" + step + "\" })")
        }
    }

    Repeater {
        model: root.count

        Rectangle {
            required property int index

            width: root.cellWidth
            height: Host.barHeight
            radius: 0

            property int workspaceId: root.firstId + index

            // Find the real Hyprland workspace, if it exists.
            property var workspace: {
                for (const ws of Hyprland.workspaces.values) {
                    if (ws.id == workspaceId)
                        return ws
                }
                return null
            }

            // Empty vs occupied
            property bool occupied: workspace !== null &&
                                    workspace.toplevels.values.length > 0

            // Currently selected workspace
            property bool focused: workspace !== null &&
                                   workspace.focused

            color: focused
                ? "#555555"
                : occupied
                    ? "black"
                    : "black"

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: index + 1
                color: focused? "#000000": occupied? "#888888": "#333333"
            }

            MouseArea {
                anchors.fill: parent

                onClicked: {
                    //workspace.activate()
                    Hyprland.dispatch("hl.dsp.focus({ workspace = " + workspaceId + " })")
                }
            }
        }
    }
}
