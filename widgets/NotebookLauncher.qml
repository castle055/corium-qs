import Quickshell
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "utils"
import "notebooks"
import "../services"

BarPopupButton {
    id: root

    implicitWidth: 48
    implicitHeight: 48

    leftSide: true
    fullHeight: true
    keyboardFocus: true

    property var screen

    Row {
        anchors.centerIn: parent
        spacing: 0

        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: ""
            color: "white"
            font.pixelSize: 18
            font.bold: false
        }
    }

    // Reopening the popup shows the browser, not a half-finished edit or
    // an old search; opening it brings Recent up to date.
    onPopupVisibleChanged: {
        if (popupVisible)
            Xournalpp.refreshRecents()
        else
            manager.reset()
    }

    // Once the volume you opened is on screen (or you were switched to its
    // window), the popup is in the way: its backdrop would swallow your first
    // tap on the page.
    Connections {
        target: Xournalpp

        function onVolumeShown() {
            root.popupVisible = false
        }
    }

    popup: NotebookManager {
        id: manager
        basePath: Quickshell.env("HOME") + "/Notes/Notebooks"
        implicitWidth: 450
        implicitHeight: screen.height - 48
    }
}
