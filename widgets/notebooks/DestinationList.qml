import QtQuick
import QtQuick.Layouts
import "../../services"
import "../utils"

// The "Move to…" list in the editors: one row per folder or notebook, named
// by its path under `basePath`. Tapping a row emits `picked`.
ColumnLayout {
    id: list

    required property string basePath
    property var destinations: []
    property bool notebooks: false

    signal picked(string path)

    spacing: Style.s(6)

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: list.destinations.length === 0
        text: list.notebooks ? "There's no other notebook to move it to." : "There's no other folder to move it to."
        color: "#777777"
        font.pixelSize: 13
    }

    Repeater {
        model: list.destinations

        delegate: Rectangle {
            id: row

            required property string modelData

            Layout.fillWidth: true
            implicitHeight: Style.s(44)
            radius: Style.radius
            color: rowMouse.pressed ? "#404040" : "#1c1c1c"

            Text {
                textFormat: Text.PlainText
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.leftMargin: Style.s(14)
                anchors.rightMargin: Style.s(14)
                anchors.verticalCenter: parent.verticalCenter

                text: String.fromCodePoint(list.notebooks ? 0xF02D : 0xF07B) + "   "
                      + (row.modelData === list.basePath
                         ? list.basePath.substring(list.basePath.lastIndexOf("/") + 1)
                         : row.modelData.substring(list.basePath.length + 1).split("/").join(" / "))
                color: "white"
                font.pixelSize: 14
                font.family: "NotoSans Nerd Font Propo"
                elide: Text.ElideMiddle
            }

            ClickArea {
                id: rowMouse

                anchors.fill: parent
                onClicked: list.picked(row.modelData)
            }
        }
    }
}
