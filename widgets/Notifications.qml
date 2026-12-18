pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import "utils"
import "../services"

// dunst's notification history (both machines run dunst). The bar shows a bell (with a badge
// counting notifications that arrived since the popup was last opened), or
// a crossed-out bell while do-not-disturb is on. The popup lists the history,
// newest first; clicking one brings up the app that sent it, × removes it,
// and there's a
// do-not-disturb switch and "Clear all". See services/Dunst.qml.
BarPopupButton {
    id: root

    property var screen

    readonly property string iconFont: "NotoSans Nerd Font Propo"

    // On the desktop, Host.buttonPadding either side of the bell like the
    // other bar buttons; on the tablet, square for touch.
    implicitWidth: Host.desktop ? bell.implicitWidth + 2 * Host.buttonPadding : Host.barHeight
    implicitHeight: Host.barHeight

    visible: Dunst.available

    onPopupVisibleChanged: {
        if (popupVisible) {
            Dunst.refresh()
            Dunst.markSeen()
        }
    }

    // Opening the popup marks what arrives while it's open as seen too.
    Connections {
        target: Dunst
        function onHistoryChanged() {
            if (root.popupVisible)
                Dunst.markSeen()
        }
    }

    function glyph(codepoint) {
        return String.fromCodePoint(codepoint)
    }

    // A minute-by-minute clock for the ages, only while the popup is open.
    property date now: new Date()

    Timer {
        interval: 60000
        repeat: true
        running: root.popupVisible
        onTriggered: root.now = new Date()
    }

    // "now", "5 min", "3 h", "yesterday 14:02", "12 Oct 09:30"
    function age(date) {
        const seconds = (root.now - date) / 1000
        if (seconds < 60)
            return "now"
        if (seconds < 3600)
            return Math.floor(seconds / 60) + " min"
        const today = new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate())
        if (date >= today)
            return Math.floor(seconds / 3600) + " h"
        if (date >= new Date(today - 86400000))
            return "yesterday " + Qt.formatTime(date, "HH:mm")
        return Qt.formatDateTime(date, "d MMM HH:mm")
    }

    Item {
        anchors.centerIn: parent
        width: bell.implicitWidth
        height: bell.implicitHeight

        Text {
            id: bell

            text: root.glyph(Dunst.paused ? 0xF009B : Dunst.unseen > 0 ? 0xF009A : 0xF009C)   // bell-off / bell / bell-outline
            color: Dunst.paused ? "gray" : "white"
            font.pixelSize: 18
            font.family: root.iconFont
        }

        // How many arrived since the popup was last opened.
        Rectangle {
            visible: Dunst.unseen > 0 && !Dunst.paused
            x: bell.width - width / 2 - 2
            y: -3
            width: Math.max(height, count.implicitWidth + 6)
            height: 14
            radius: 7
            color: "#80bfff"

            Text {
                id: count

                anchors.centerIn: parent
                text: Dunst.unseen > 99 ? "99+" : Dunst.unseen
                color: "#202020"
                font.pixelSize: 9
                font.bold: true
            }
        }
    }

    popup: Rectangle {
        implicitWidth: 420
        // Grows with the list, up to two thirds of the screen.
        implicitHeight: Math.min(content.implicitHeight + 36,
                                 root.screen ? root.screen.height * 2 / 3 : 700)
        color: "transparent"

        ColumnLayout {
            id: content

            x: 18
            y: 18
            width: parent.width - 36
            height: parent.height - 36
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 10

                Text {
                    Layout.fillWidth: true
                    text: "Notifications"
                    color: "white"
                    font.pixelSize: 18
                    font.bold: true
                }

                Text {
                    text: "Do not disturb"
                    color: "#aaaaaa"
                    font.pixelSize: 12
                }

                Toggle {
                    checked: Dunst.paused
                    onToggled: Dunst.setPaused(!Dunst.paused)
                }
            }

            Text {
                Layout.fillWidth: true
                visible: Dunst.paused
                text: Dunst.waiting > 0
                      ? (Dunst.waiting === 1 ? "1 notification is" : Dunst.waiting + " notifications are")
                        + " waiting; they'll show when do-not-disturb is turned off."
                      : "New notifications will wait until do-not-disturb is turned off."
                color: "#aaaaaa"
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 8
                Layout.bottomMargin: 8
                visible: Dunst.history.length === 0
                text: "No notifications."
                color: "#777777"
                font.pixelSize: 13
                horizontalAlignment: Text.AlignHCenter
            }

            Flickable {
                id: list

                Layout.fillWidth: true
                Layout.fillHeight: true
                Layout.preferredHeight: cards.implicitHeight
                visible: Dunst.history.length > 0

                contentHeight: cards.implicitHeight
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                ScrollBar.vertical: ScrollBar {}

                Column {
                    id: cards

                    width: list.width
                    spacing: 8

                    Repeater {
                        model: ScriptModel {
                            values: Dunst.history
                            objectProp: "id"
                        }

                        delegate: NotificationCard {
                            width: cards.width
                        }
                    }
                }
            }

            ActionButton {
                Layout.fillWidth: true
                visible: Dunst.history.length > 0
                text: root.glyph(0xF039F) + "  Clear all"   // notification-clear-all
                onClicked: Dunst.clear()
            }
        }
    }

    // One notification: icon, app and age, summary and body. Click to bring
    // up the app that sent it (Dunst.activate); × just removes it.
    component NotificationCard: Rectangle {
        id: card

        required property var modelData
        readonly property bool critical: modelData.urgency === "CRITICAL"

        implicitHeight: row.implicitHeight + 24
        radius: 12
        color: cardMouse.pressed ? "#303030" : cardMouse.containsMouse ? "#262626" : "#1c1c1c"
        border.width: critical ? 1 : 0
        border.color: "#ff5555"

        MouseArea {
            id: cardMouse

            anchors.fill: parent
            hoverEnabled: true
            onClicked: {
                Dunst.activate(card.modelData)
                root.popupVisible = false
            }
        }

        RowLayout {
            id: row

            x: 14
            y: 12
            width: parent.width - 28
            spacing: 12

            // The icon dunst used, else the app's icon from the theme.
            IconImage {
                Layout.alignment: Qt.AlignTop
                implicitSize: 32
                source: card.modelData.iconPath
                        ? (card.modelData.iconPath.startsWith("/") ? "file://" + card.modelData.iconPath
                                                                   : Quickshell.iconPath(card.modelData.iconPath, true))
                        : Quickshell.iconPath(card.modelData.appName.toLowerCase(), "dialog-information")
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                RowLayout {
                    Layout.fillWidth: true
                    spacing: 6

                    Text {
                        Layout.fillWidth: true
                        text: card.modelData.appName
                        color: "#777777"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }

                    Text {
                        text: root.age(card.modelData.time)
                        color: "#777777"
                        font.pixelSize: 11
                    }
                }

                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: card.modelData.summary
                    color: card.critical ? "#ff7777" : "white"
                    font.pixelSize: 13
                    font.bold: true
                    wrapMode: Text.Wrap
                    maximumLineCount: 2
                    elide: Text.ElideRight
                }

                Text {
                    Layout.fillWidth: true
                    visible: text.length > 0
                    text: card.modelData.body
                    color: "#aaaaaa"
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                    maximumLineCount: 4
                    elide: Text.ElideRight
                }
            }

            IconButton {
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: -8
                Layout.rightMargin: -8
                // Finger-sized on the tablet.
                implicitWidth: Host.tablet ? 44 : 32
                implicitHeight: Host.tablet ? 44 : 32
                text: root.glyph(0xF0156)   // close
                textSize: 16
                opacity: cardMouse.containsMouse || hovered.hovered ? 1 : 0.4
                onClicked: Dunst.remove(card.modelData.id)

                HoverHandler {
                    id: hovered
                }
            }
        }
    }
}
