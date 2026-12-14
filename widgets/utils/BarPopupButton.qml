import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Services.Pipewire
import "../../services"

Item {
    id: root

    implicitHeight: Host.barHeight

    property bool popupVisible: false
    //default property alias content: popupWindow.data
    property alias popup: popupWindow.content
    property alias leftSide: popupWindow.leftSide
    property alias fullHeight: popupWindow.fullHeight
    property alias keyboardFocus: popupWindow.keyboardFocus

    // Keep PopupState.current in sync so opening this popup closes any other.
    onPopupVisibleChanged: {
        if (popupVisible)
            PopupState.current = root
        else if (PopupState.current === root)
            PopupState.current = null
    }

    Connections {
        target: PopupState
        function onCurrentChanged() {
            if (PopupState.current !== root)
                root.popupVisible = false
        }
    }

    Rectangle {
        width: parent.width
        height: Host.barHeight
        anchors.verticalCenter: parent.verticalCenter
        //radius: 20
        color: root.popupVisible? "#222222": "transparent"
    }

    MouseArea {
        anchors.fill: parent

        hoverEnabled: true

        onEntered: {
        }

        onExited: {
        }

        onClicked: {
            root.popupVisible = true
        }

        property var wheel_acc: 0
    }

    OrganicPopUp {
        id: popupWindow
        // Open on the same screen as the bar this button is in.
        screen: root.QsWindow.window ? root.QsWindow.window.screen : null
        visible: root.popupVisible
        onDismissed: root.popupVisible = false
    }
}
