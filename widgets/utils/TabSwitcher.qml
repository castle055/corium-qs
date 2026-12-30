import QtQuick
import "../../services"

// A row of equally wide tabs for switching between the pages of a popup.
// (Not called TabBar so it doesn't clash with QtQuick.Controls' TabBar.)
//
//   TabSwitcher {
//       model: [{ value: "calendar", label: "Calendar" }, { value: "timers", label: "Timers" }]
//       current: root.page
//       onActivated: value => root.page = value
//   }
Rectangle {
    id: switcher

    // [{ value, label }]
    property var model: []
    // The value of the selected tab.
    property string current

    signal activated(string value)

    implicitHeight: Style.compact ? 32 : 44
    radius: Style.compact ? 9 : 12
    color: "#1c1c1c"

    readonly property int inset: Style.compact ? 3 : 4
    readonly property int count: Math.max(1, model.length)
    readonly property int selectedIndex: {
        for (let i = 0; i < model.length; i++)
            if (model[i].value === current)
                return i
        return -1
    }

    // The selected tab's background, sliding between tabs on the desktop.
    Rectangle {
        visible: switcher.selectedIndex >= 0
        x: switcher.inset + switcher.selectedIndex * (tabs.width / switcher.count)
        y: switcher.inset
        width: tabs.width / switcher.count
        height: tabs.height
        radius: switcher.radius - switcher.inset
        color: "#353535"

        Behavior on x {
            enabled: Style.compact
            NumberAnimation { duration: 140; easing.type: Easing.OutCubic }
        }
    }

    Row {
        id: tabs

        anchors.fill: parent
        anchors.margins: switcher.inset

        Repeater {
            model: switcher.model

            delegate: Rectangle {
                id: tab

                required property var modelData
                readonly property bool selected: switcher.current === modelData.value

                width: tabs.width / switcher.count
                height: tabs.height
                radius: switcher.radius - switcher.inset
                color: selected ? "transparent"
                     : tabMouse.pressed ? "#262626"
                     : tabMouse.containsMouse ? "#232323"
                     : "transparent"

                Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    text: tab.modelData.label
                    color: tab.selected ? "white" : tabMouse.containsMouse ? "#dddddd" : "#aaaaaa"
                    font.pixelSize: Style.compact ? 13 : 14
                    font.bold: tab.selected
                }

                MouseArea {
                    id: tabMouse

                    anchors.fill: parent
                    hoverEnabled: Style.hover
                    cursorShape: Style.cursor
                    onClicked: switcher.activated(tab.modelData.value)
                }
            }
        }
    }
}
