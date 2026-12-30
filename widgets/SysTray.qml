pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Services.SystemTray
import "utils"
import "../services"

// The system tray, folded into one button at the right end of the bar. The
// bar shows a chevron (blue while an item asks for attention); the popup
// lists the items, one row each. Clicking a row activates the item (or opens
// its menu if it only has a menu); right click, a long press or the row's
// "⋮" button opens the item's menu inside the popup, with submenus opening
// in place and a back row to return. Hidden while the tray is empty.
BarPopupButton {
    id: root

    readonly property string iconFont: "NotoSans Nerd Font Propo"
    readonly property var items: SystemTray.items.values
    readonly property bool attention: items.some(i => i.status === Status.NeedsAttention)

    // The open menu: [{ item, handle, title }, …], the item's menu first and
    // a submenu after it for each level opened. Empty shows the item list.
    property var menuStack: []
    readonly property var currentMenu: menuStack.length > 0 ? menuStack[menuStack.length - 1] : null

    function itemTitle(item) {
        return item.title || item.tooltipTitle || item.id
    }

    // DBus menus mark access keys with "_" ("__" is a literal underscore).
    function entryText(text) {
        return text.replace(/__/g, "\u0000").replace(/_/g, "").replace(/\u0000/g, "_")
    }

    function openMenu(item, handle, title) {
        root.menuStack = root.menuStack.concat([{ item: item, handle: handle, title: title }])
    }

    function back() {
        root.menuStack = root.menuStack.slice(0, -1)
    }

    visible: items.length > 0
    onVisibleChanged: if (!visible) popupVisible = false
    onPopupVisibleChanged: if (!popupVisible) menuStack = []
    // The item whose menu is open went away.
    onItemsChanged: if (menuStack.length > 0 && !items.includes(menuStack[0].item)) menuStack = []

    implicitWidth: chevron.implicitWidth + 2 * Host.buttonPadding
    implicitHeight: Host.barHeight

    Text {
        id: chevron
        textFormat: Text.PlainText

        anchors.centerIn: parent
        text: String.fromCodePoint(root.popupVisible ? 0xF0143 : 0xF0140)   // chevron-up / chevron-down
        color: root.attention ? Style.accent : "white"
        font.pixelSize: Host.desktop ? 18 : 22
        font.family: root.iconFont
    }

    QsMenuOpener {
        id: opener
        menu: root.currentMenu ? root.currentMenu.handle : null
    }

    popup: Item {
        implicitWidth: Style.w(280)
        implicitHeight: list.implicitHeight + 2 * Style.popupPadding

        ColumnLayout {
            id: list

            x: Style.popupPadding
            y: Style.popupPadding
            width: parent.width - 2 * Style.popupPadding
            spacing: Style.s(2)

            // ---- The items ----

            Repeater {
                model: root.currentMenu ? [] : root.items

                delegate: Rectangle {
                    id: itemRow

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredHeight: Style.rowHeight
                    radius: Style.radius
                    color: rowMouse.pressed ? "#303030" : "transparent"

                    ClickArea {
                        id: rowMouse

                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton

                        onClicked: mouse => {
                            const item = itemRow.modelData
                            if (item.hasMenu && (mouse.button === Qt.RightButton || item.onlyMenu)) {
                                root.openMenu(item, item.menu, root.itemTitle(item))
                            } else if (mouse.button === Qt.LeftButton) {
                                item.activate()
                                root.popupVisible = false
                            }
                        }
                        onPressAndHold: {
                            if (itemRow.modelData.hasMenu)
                                root.openMenu(itemRow.modelData, itemRow.modelData.menu, root.itemTitle(itemRow.modelData))
                        }
                    }

                    IconImage {
                        id: itemIcon

                        anchors.left: parent.left
                        anchors.leftMargin: Style.s(12)
                        anchors.verticalCenter: parent.verticalCenter
                        implicitSize: Style.compact ? 18 : 24
                        source: itemRow.modelData.icon
                    }

                    Text {
                        textFormat: Text.PlainText

                        anchors.left: itemIcon.right
                        anchors.leftMargin: Style.s(12)
                        anchors.right: menuButton.visible ? menuButton.left : parent.right
                        anchors.rightMargin: Style.s(8)
                        anchors.verticalCenter: parent.verticalCenter

                        text: root.itemTitle(itemRow.modelData)
                        color: itemRow.modelData.status === Status.NeedsAttention ? Style.accent : "white"
                        font.pixelSize: Style.compact ? 13 : 14
                        elide: Text.ElideRight
                    }

                    // The menu, reachable without a right click (the tablet).
                    Rectangle {
                        id: menuButton

                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        visible: itemRow.modelData.hasMenu && !itemRow.modelData.onlyMenu
                        width: Style.rowHeight
                        height: Style.rowHeight
                        radius: Style.radius
                        color: menuMouse.pressed ? "#404040" : "transparent"

                        Text {
                            textFormat: Text.PlainText
                            anchors.centerIn: parent
                            text: String.fromCodePoint(0xF01D9)   // dots-vertical
                            color: "#aaaaaa"
                            font.pixelSize: Style.iconSize
                            font.family: root.iconFont
                        }

                        ClickArea {
                            id: menuMouse
                            anchors.fill: parent
                            onClicked: root.openMenu(itemRow.modelData, itemRow.modelData.menu, root.itemTitle(itemRow.modelData))
                        }
                    }
                }
            }

            // ---- An open menu ----

            // Back to the item list, or the menu above.
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: Style.rowHeight
                visible: root.currentMenu !== null
                radius: Style.radius
                color: backMouse.pressed ? "#303030" : "transparent"

                ClickArea {
                    id: backMouse
                    anchors.fill: parent
                    onClicked: root.back()
                }

                Text {
                    id: backIcon
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: Style.s(10)
                    anchors.verticalCenter: parent.verticalCenter
                    text: String.fromCodePoint(0xF0141)   // chevron-left
                    color: "#aaaaaa"
                    font.pixelSize: Style.iconSize
                    font.family: root.iconFont
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.left: backIcon.right
                    anchors.leftMargin: Style.s(10)
                    anchors.right: parent.right
                    anchors.rightMargin: Style.s(10)
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.currentMenu ? root.currentMenu.title : ""
                    color: "white"
                    font.pixelSize: Style.compact ? 13 : 14
                    font.bold: true
                    elide: Text.ElideRight
                }
            }

            Rectangle {
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                visible: root.currentMenu !== null
                color: "#333333"
            }

            Repeater {
                model: root.currentMenu ? opener.children : []

                delegate: Item {
                    id: entry

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.preferredHeight: modelData.isSeparator ? Style.s(9) : Style.rowHeight

                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width - 2 * Style.s(10)
                        height: 1
                        visible: entry.modelData.isSeparator
                        color: "#333333"
                    }

                    Rectangle {
                        anchors.fill: parent
                        visible: !entry.modelData.isSeparator
                        radius: Style.radius
                        color: entryMouse.pressed ? "#303030" : "transparent"
                        opacity: entry.modelData.enabled ? 1 : 0.4

                        ClickArea {
                            id: entryMouse
                            anchors.fill: parent
                            enabled: entry.modelData.enabled
                            onClicked: {
                                if (entry.modelData.hasChildren) {
                                    root.openMenu(root.currentMenu.item, entry.modelData, root.entryText(entry.modelData.text))
                                } else {
                                    entry.modelData.triggered()
                                    root.popupVisible = false
                                }
                            }
                        }

                        // A check box or radio button's state, or the
                        // entry's own icon.
                        Item {
                            id: entryLead

                            anchors.left: parent.left
                            anchors.leftMargin: Style.s(10)
                            anchors.verticalCenter: parent.verticalCenter
                            width: Style.compact ? 16 : 22
                            height: width

                            Text {
                                textFormat: Text.PlainText
                                anchors.centerIn: parent
                                visible: entry.modelData.buttonType !== QsMenuButtonType.None
                                text: {
                                    const on = entry.modelData.checkState === Qt.Checked
                                    if (entry.modelData.buttonType === QsMenuButtonType.RadioButton)
                                        return String.fromCodePoint(on ? 0xF043E : 0xF043D)   // radiobox-marked / blank
                                    return String.fromCodePoint(on ? 0xF0C52 : 0xF0131)       // checkbox-marked-outline / blank-outline
                                }
                                color: entry.modelData.checkState === Qt.Checked ? Style.accent : "#aaaaaa"
                                font.pixelSize: Style.iconSize
                                font.family: root.iconFont
                            }

                            IconImage {
                                anchors.fill: parent
                                visible: entry.modelData.buttonType === QsMenuButtonType.None
                                         && entry.modelData.icon !== ""
                                source: entry.modelData.icon
                            }
                        }

                        Text {
                            textFormat: Text.PlainText
                            anchors.left: entryLead.right
                            anchors.leftMargin: Style.s(10)
                            anchors.right: submenuIcon.left
                            anchors.rightMargin: Style.s(6)
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.entryText(entry.modelData.text)
                            color: "white"
                            font.pixelSize: Style.compact ? 13 : 14
                            elide: Text.ElideRight
                        }

                        Text {
                            id: submenuIcon
                            textFormat: Text.PlainText
                            anchors.right: parent.right
                            anchors.rightMargin: Style.s(10)
                            anchors.verticalCenter: parent.verticalCenter
                            text: entry.modelData.hasChildren ? String.fromCodePoint(0xF0142) : ""   // chevron-right
                            color: "#aaaaaa"
                            font.pixelSize: Style.iconSize
                            font.family: root.iconFont
                        }
                    }
                }
            }
        }
    }
}
