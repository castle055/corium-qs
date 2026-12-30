import QtQuick
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland
import "../services"

// The windows on the active workspace of this bar's monitor, as tabs with the
// app's icon and the window title. Click to focus, middle-click to close.
// Tabs share the width like browser tabs (see OpenNotebooks).
Item {
    id: root

    required property var screen

    readonly property int maxTabWidth: 260
    readonly property int minTabWidth: 90
    readonly property int tabSpacing: 4

    readonly property var monitor: Hyprland.monitorFor(screen)
    readonly property var workspace: monitor ? monitor.activeWorkspace : null

    readonly property var windows: workspace
                                   ? workspace.toplevels.values.filter(toplevel => toplevel.title.length > 0)
                                   : []

    readonly property real tabWidth: {
        const count = windows.length
        if (count === 0)
            return maxTabWidth
        const fair = (width - tabSpacing * (count - 1)) / count
        return Math.max(minTabWidth, Math.min(maxTabWidth, Math.floor(fair)))
    }

    function iconFor(toplevel) {
        const appId = toplevel.wayland ? toplevel.wayland.appId : ""
        const entry = appId ? DesktopEntries.heuristicLookup(appId) : null
        return Quickshell.iconPath(entry ? entry.icon : appId, "application-x-executable")
    }

    clip: true

    Row {
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.tabSpacing

        Repeater {
            model: ScriptModel {
                values: root.windows
                objectProp: "address"
            }

            Rectangle {
                id: tab

                required property var modelData

                readonly property bool focused: modelData.activated

                anchors.verticalCenter: parent.verticalCenter
                width: root.tabWidth
                height: Host.barHeight - 8
                radius: 6
                color: focused ? "#303030" : tabMouse.containsMouse ? "#1c1c1c" : "transparent"

                Behavior on width {
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                IconImage {
                    id: icon

                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: 16
                    source: root.iconFor(tab.modelData)
                }

                Text {
                    id: label
                    textFormat: Text.PlainText

                    anchors.left: icon.right
                    anchors.right: parent.right
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter

                    text: tab.modelData.title
                    elide: Text.ElideRight
                    color: tab.focused ? "white" : "#888888"
                    font.pointSize: 10
                }

                MouseArea {
                    id: tabMouse

                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton

                    onClicked: (mouse) => {
                        const window = "address:0x" + tab.modelData.address
                        if (mouse.button === Qt.MiddleButton)
                            Hyprland.dispatch("hl.dsp.window.close({window = \"" + window + "\"})")
                        else
                            Hyprland.dispatch("hl.dsp.focus({window = \"" + window + "\"})")
                    }
                }

                // Full title below the tab, only when it's cut off.
                Timer {
                    id: tooltipDelay
                    interval: 500
                    running: tabMouse.containsMouse && label.truncated
                }

                PopupWindow {
                    anchor.item: tab
                    anchor.rect.x: (tab.width - implicitWidth) / 2
                    anchor.rect.y: tab.height + 8

                    visible: tabMouse.containsMouse && label.truncated && !tooltipDelay.running
                    implicitWidth: tooltipText.implicitWidth + 20
                    implicitHeight: tooltipText.implicitHeight + 12
                    color: "transparent"

                    Rectangle {
                        anchors.fill: parent
                        radius: 8
                        color: "#222222"

                        Text {
                            id: tooltipText
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            text: tab.modelData.title
                            color: "#CCCCCC"
                            font.pointSize: 10
                        }
                    }
                }
            }
        }
    }
}
