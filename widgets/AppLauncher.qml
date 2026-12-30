import Quickshell
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "utils"
import "../services"

BarPopupButton {
    id: root

    // On the desktop, 12 px either side of the icon like the other bar
    // buttons; on the tablet, square for touch.
    implicitWidth: Host.desktop ? icon.implicitWidth + 24 : Host.barHeight
    implicitHeight: Host.barHeight

    leftSide: true
    fullHeight: true
    // Let the search field take keyboard focus, including from the on-screen keyboard.
    keyboardFocus: true

    property var screen

    // Start every opening with an empty search.
    onPopupVisibleChanged: {
        if (!popupVisible)
            searchField.text = ""
    }

    Row {
        anchors.centerIn: parent
        spacing: 0

        Text {
            id: icon
            textFormat: Text.PlainText

            anchors.verticalCenter: parent.verticalCenter
            text: "󱓟"
            color: "white"
            font.pixelSize: 18
        }
    }

    popup: Rectangle {
        id: launcherPanel

        implicitWidth: Style.w(800)
        implicitHeight: root.screen.height - Host.barHeight

        color: "transparent"

        ClickArea {
            anchors.fill: parent

            // Prevent clicks inside the launcher from reaching
            // the background MouseArea.
            onClicked: function(mouse) {
                //root.dismissed()
                mouse.accepted = true
            }
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Style.s(24)
            spacing: Style.s(16)

            Text {
                textFormat: Text.PlainText
                text: "Applications"

                color: "white"
                font.pixelSize: Style.f(24)
                font.bold: true

                Layout.fillWidth: true
            }

            InputField {
                id: searchField

                Layout.fillWidth: true
                Layout.preferredHeight: Style.s(52)

                placeholderText: "Search applications..."
                font.pixelSize: Style.f(18)

                // Results start right under the field, above the on-screen keyboard.
                onTextChanged: applicationsScroll.contentItem.contentY = 0
            }

            //PersistentProperties {
                //    id: launcherState

                //    property list<string> favorites: []
                //    property list<string> recents: []

                //    function launchApplication(app) {
                //        app.execute()

                //        recents = [
                //            app.id,
                //            ...recents.filter(id => id !== app.id)
                //        ].slice(0, 10)
                //    }

                //    function toggleFavorite(app) {
                //        if (favorites.includes(app.id)) {
                //            favorites = favorites.filter(id => id !== app.id)
                //        } else {
                //            favorites = [...favorites, app.id]
                //        }
                //    }
                //}

                ScriptModel {
                    id: favoriteApplications

                    values: LauncherState.favorites
                    .map(id => DesktopEntries.byId(id))
                    .filter(app => app !== null)
                }

                ScriptModel {
                    id: recentApplications

                    values: LauncherState.recents
                    .map(id => DesktopEntries.byId(id))
                    .filter(app => app !== null)
                }

                ScriptModel {
                    id: filteredApplications

                    values: DesktopEntries.applications.values.filter(
                        app => {
                            const query = searchField.text.toLowerCase().trim()


                            const name = (app.name || "").toLowerCase()
                            const genericName = (app.genericName || "").toLowerCase()
                            const comment = (app.comment || "").toLowerCase()

                            return (name.includes(query)
                            || genericName.includes(query)
                            || comment.includes(query))
                            && !app.runInTerminal
                        }).sort(function(a, b) {
                            var textA = a.name.toUpperCase();
                            var textB = b.name.toUpperCase();
                            return (textA < textB) ? -1 : (textA > textB) ? 1 : 0;
                        }
                    )
                }

                ScrollView {
                    id: applicationsScroll

                    // While searching, only the matches are shown.
                    readonly property bool searching: searchField.text.trim() !== ""

                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true

                    Column {
                        width: parent.width
                        spacing: Style.s(16)

                        Column {
                            width: parent.width
                            spacing: Style.s(16)
                            visible: !applicationsScroll.searching

                            Text {
                                textFormat: Text.PlainText
                                text: "Favorites"

                                color: "white"
                                font.pixelSize: Style.f(24)
                                font.bold: true

                                Layout.fillWidth: true
                            }

                            Grid {
                                id: favApplicationsGrid

                                columns: 5
                                width: parent.width

                                Repeater {
                                    model: favoriteApplications

                                    delegate: Item {
                                        id: favApplicationDelegate

                                        required property var modelData

                                        width: Math.max(10, Math.floor(parent.width / favApplicationsGrid.columns))
                                        height: Style.s(120)


                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: Style.s(6)

                                            radius: Style.s(12)

                                            color: applicationMouseArea.pressed
                                            ? "#505050"
                                            : applicationMouseArea.containsMouse
                                            ? "#383838"
                                            : "#292929"

                                            Column {
                                                anchors.centerIn: parent
                                                width: parent.width - 2 * Style.s(6)

                                                spacing: Style.s(8)

                                                Image {
                                                    anchors.horizontalCenter: parent.horizontalCenter

                                                    width: Style.s(48)
                                                    height: Style.s(48)

                                                    source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                                                    //fillMode: Image.PreserveAspectFit

                                                    //visible: source !== ""
                                                }

                                                Text {
                                                    textFormat: Text.PlainText
                                                    width: parent.width

                                                    text: modelData.name || "Unnamed application"

                                                    color: "white"
                                                    font.pixelSize: 15

                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 2
                                                    wrapMode: Text.WordWrap
                                                }
                                            }

                                            ClickArea {
                                                id: applicationMouseArea

                                                anchors.fill: parent

                                                onClicked: {
                                                    LauncherState.launchApplication(modelData)
                                                    root.popupVisible = false
                                                }
                                            }
                                        }
                                    }
                                }

                            }
                        }

                        Column {
                            width: parent.width
                            spacing: Style.s(16)
                            visible: !applicationsScroll.searching

                            Text {
                                textFormat: Text.PlainText
                                text: "Recent"

                                color: "white"
                                font.pixelSize: Style.f(24)
                                font.bold: true

                                Layout.fillWidth: true
                            }

                            Grid {
                                id: recentApplicationsGrid

                                columns: 5
                                width: parent.width

                                Repeater {
                                    model: recentApplications

                                    delegate: Item {
                                        id: recentApplicationDelegate

                                        required property var modelData

                                        width: Math.max(10, Math.floor(parent.width / recentApplicationsGrid.columns))
                                        height: Style.s(120)


                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: Style.s(6)

                                            radius: Style.s(12)

                                            color: applicationMouseArea.pressed
                                            ? "#505050"
                                            : applicationMouseArea.containsMouse
                                            ? "#383838"
                                            : "#292929"

                                            Column {
                                                anchors.centerIn: parent
                                                width: parent.width - 2 * Style.s(6)

                                                spacing: Style.s(8)

                                                Image {
                                                    anchors.horizontalCenter: parent.horizontalCenter

                                                    width: Style.s(48)
                                                    height: Style.s(48)

                                                    source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                                                    //fillMode: Image.PreserveAspectFit

                                                    //visible: source !== ""
                                                }

                                                Text {
                                                    textFormat: Text.PlainText
                                                    width: parent.width

                                                    text: modelData.name || "Unnamed application"

                                                    color: "white"
                                                    font.pixelSize: 15

                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 2
                                                    wrapMode: Text.WordWrap
                                                }
                                            }

                                            ClickArea {
                                                id: applicationMouseArea

                                                anchors.fill: parent

                                                onClicked: {
                                                    LauncherState.launchApplication(modelData)
                                                    root.popupVisible = false
                                                }
                                            }
                                        }
                                    }
                                }

                            }
                        }

                        Column {
                            width: parent.width
                            spacing: Style.s(16)

                            Text {
                                textFormat: Text.PlainText
                                text: applicationsScroll.searching
                                      ? (filteredApplications.values.length > 0 ? "Results" : "No applications found")
                                      : "All Applications"

                                color: "white"
                                font.pixelSize: Style.f(24)
                                font.bold: true

                                Layout.fillWidth: true
                            }

                            Grid {
                                id: applicationsGrid

                                columns: 6
                                width: parent.width

                                Repeater {
                                    model: filteredApplications

                                    delegate: Item {
                                        id: applicationDelegate

                                        required property var modelData

                                        width: Math.max(10, Math.floor(parent.width / applicationsGrid.columns))
                                        height: Style.s(120)


                                        Rectangle {
                                            anchors.fill: parent
                                            anchors.margins: Style.s(6)

                                            radius: Style.s(12)

                                            color: applicationMouseArea.pressed
                                            ? "#505050"
                                            : applicationMouseArea.containsMouse
                                            ? "#383838"
                                            : "#292929"

                                            Column {
                                                anchors.centerIn: parent
                                                width: parent.width - 2 * Style.s(6)

                                                spacing: Style.s(10)

                                                Image {
                                                    anchors.horizontalCenter: parent.horizontalCenter

                                                    width: Style.s(30)
                                                    height: Style.s(30)

                                                    source: Quickshell.iconPath(modelData.icon, "application-x-executable")
                                                    //fillMode: Image.PreserveAspectFit

                                                    //visible: source !== ""
                                                }

                                                Text {
                                                    textFormat: Text.PlainText
                                                    width: parent.width

                                                    text: modelData.name || "Unnamed application"

                                                    color: "white"
                                                    font.pixelSize: 12

                                                    horizontalAlignment: Text.AlignHCenter
                                                    elide: Text.ElideRight
                                                    maximumLineCount: 2
                                                    wrapMode: Text.WordWrap
                                                }
                                            }

                                            // Favorite button
                                            Rectangle {
                                                id: favoriteButton

                                                anchors.top: parent.top
                                                anchors.right: parent.right

                                                anchors.topMargin: 4
                                                anchors.rightMargin: 4

                                                width: Style.s(28)
                                                height: Style.s(28)

                                                radius: Style.largeRadius

                                                color: favoriteMouseArea.pressed
                                                ? "#606060"
                                                : favoriteMouseArea.containsMouse
                                                ? "#484848"
                                                : "#00000000"

                                                Text {
                                                    textFormat: Text.PlainText
                                                    //anchors.centerIn: parent
                                                    x: 5
                                                    y: -9

                                                    text: LauncherState.favorites.includes(modelData.id) ? "★" : "☆"
                                                    color: LauncherState.favorites.includes(modelData.id)
                                                    ? "#ffd166"
                                                    : "#b0b0b0"

                                                    font.pixelSize: Style.f(28)
                                                }

                                                ClickArea {
                                                    id: favoriteMouseArea

                                                    anchors.fill: parent

                                                    onClicked: {
                                                        LauncherState.toggleFavorite(modelData)
                                                        mouse.accepted = true
                                                    }
                                                }
                                            }

                                            MouseArea {
                                                id: applicationMouseArea

                                                anchors.fill: parent
                                                z: -1

                                                onClicked: {
                                                    LauncherState.launchApplication(modelData)
                                                    root.popupVisible = false
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
    }
}
//Item {
//    id: root
//
//    property bool open: false
//    property var screen
//
//    Layout.fillHeight: true
//    Layout.preferredWidth: 40
//    Layout.minimumWidth: 40
//
//    implicitWidth: 40
//    implicitHeight: 30
//
//    Rectangle {
//        anchors.fill: parent
//        color: mouseArea.pressed
//            ? "#404040"
//            : mouseArea.containsMouse
//                ? "#252525"
//                : "transparent"
//
//        Text {
//            anchors.centerIn: parent
//
//            text: "☷"
//            color: "white"
//            font.pixelSize: 24
//        }
//    }
//
//    MouseArea {
//        id: mouseArea
//
//        anchors.fill: parent
//
//        onClicked: root.open = !root.open
//    }
//
//    LauncherWindow {
//        visible: root.open
//        screen: root.screen
//
//        onDismissed: root.open = false
//    }
//}
