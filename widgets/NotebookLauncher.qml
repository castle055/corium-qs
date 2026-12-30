import Quickshell
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "utils"
import "notebooks"
import "../services"

BarPopupButton {
    id: root

    // On the desktop, 12 px either side of the icon like the other bar
    // buttons; on the tablet, square for touch.
    implicitWidth: Host.desktop ? icon.implicitWidth + 24 : Host.barHeight
    implicitHeight: Host.barHeight

    leftSide: true
    fullHeight: true
    keyboardFocus: true

    property var screen

    Row {
        anchors.centerIn: parent
        spacing: 0

        Text {
            id: icon
            textFormat: Text.PlainText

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
            manager.refresh()
        else
            manager.reset()
    }

    // Once the volume you opened is on screen (or you were switched to its
    // window), the popup is in the way: its backdrop would swallow your first
    // tap on the page.
    Connections {
        target: Notebooks

        function onVolumeShown() {
            root.popupVisible = false
        }
    }

    popup: NotebookManager {
        id: manager
        basePath: Host.documentsRoot
        active: root.popupVisible
        // Wider while reading a note.
        implicitWidth: notePath ? 680 : 450
        implicitHeight: screen.height - Host.barHeight
    }
}
