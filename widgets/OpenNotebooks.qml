import QtQuick
import Quickshell
import Quickshell.Hyprland
import "../services"

Item {
    id: root

    // Tabs share the available width like browser tabs: each one is at most
    // maxTabWidth wide and shrinks down to minTabWidth as more are opened.
    // Names that don't fit are elided; hovering shows the full name.
    readonly property int maxTabWidth: 180
    readonly property int minTabWidth: 72
    readonly property int tabSpacing: 6

    readonly property real tabWidth: {
        const count = specialWorkspaces.values.length
        if (count === 0)
            return maxTabWidth
        const fair = (width - tabSpacing * (count - 1)) / count
        return Math.max(minTabWidth, Math.min(maxTabWidth, Math.floor(fair)))
    }

    // "Lecture3.v2.xopp - Xournal++" → "Lecture3.v2"
    function notebookName(title: string): string {
        let name = title.replace(/ - Xournal\+\+$/, "")
        const dot = name.lastIndexOf(".")
        if (dot > 0)
            name = name.substring(0, dot)
        return name
    }

    clip: true

    ScriptModel {
        id: specialWorkspaces

        values: {
            const result = [];

            for (const ws of Hyprland.workspaces.values) {
                if (ws.name.startsWith("doc:")) {
                    result.push(ws)
                }
            }

            return result
        }

        objectProp: "id"
    }

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.verticalCenter: parent.verticalCenter
        spacing: root.tabSpacing

        Repeater {
            model: specialWorkspaces

            Rectangle {
                id: tab

                required property var modelData

                anchors.verticalCenter: parent.verticalCenter

                width: root.tabWidth
                height: 40
                radius: 8

                property int workspaceId: modelData.id

                property var toplevel: modelData.toplevels.values.length > 0
                                       ? modelData.toplevels.values[0]
                                       : null

                // Empty vs occupied
                property bool occupied: toplevel !== null

                property string fullName: toplevel ? root.notebookName(toplevel.title) : ""

                // Currently selected workspace
                color: modelData.focused
                ? "#555555"
                : occupied
                ? "#222222"
                : "#111111"

                Behavior on width {
                    NumberAnimation { duration: 120; easing.type: Easing.OutCubic }
                }

                HoverHandler {
                    id: tabHover
                }

                MouseArea {
                    anchors.fill: parent

                    onClicked: {
                        modelData.activate()
                    }
                }

                Text {
                    id: label
                    textFormat: Text.PlainText

                    anchors.left: parent.left
                    anchors.right: closeButtonBg.left
                    anchors.leftMargin: 10
                    anchors.rightMargin: 4
                    anchors.verticalCenter: parent.verticalCenter

                    text: tab.fullName
                    elide: Text.ElideRight
                    color: modelData.focused? "#000000": occupied? "#888888": "#333333"
                    font.pointSize: 10
                    font.bold: modelData.focused
                }

                Rectangle {
                    id: closeButtonBg

                    anchors.verticalCenter: parent.verticalCenter

                    x: parent.width - width - 5
                    width: 30
                    height: 30
                    radius: width/2

                    color: closeButton.containsMouse? "#CC0000": "transparent"

                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: ""
                        color: closeButton.containsMouse? "#000000": "#444444"
                        font.pointSize: 10
                        font.family: "NotoSans Nerd Font Propo"
                        font.bold: modelData.focused
                    }

                    MouseArea {
                        id: closeButton
                        anchors.fill: parent
                        hoverEnabled: true

                        onClicked: {
                            if (!tab.toplevel)
                                return
                            if (modelData.focused) {
                                Hyprland.dispatch("hl.dsp.focus({workspace = \"previous_per_monitor\"})")
                            }
                            Hyprland.dispatch("hl.dsp.window.close({window = \"address:0x" + tab.toplevel.address + "\"})")
                        }
                    }
                }

                // Full name below the tab, only when the label is cut off.
                Timer {
                    id: tooltipDelay
                    interval: 500
                    running: tabHover.hovered && label.truncated
                }

                PopupWindow {
                    anchor.item: tab
                    anchor.rect.x: (tab.width - implicitWidth) / 2
                    anchor.rect.y: tab.height + 10

                    visible: tabHover.hovered && label.truncated && !tooltipDelay.running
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
                            text: tab.fullName
                            color: "#CCCCCC"
                            font.pointSize: 10
                        }
                    }
                }
            }
        }
    }
}
