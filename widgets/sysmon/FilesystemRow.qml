import QtQuick
import "../../services"

// A filesystem's mount point, a bar of how full it is, used / size, and
// what's still available.
Item {
    id: row

    required property var modelData
    readonly property real percent: 100 * modelData.used / modelData.size
    property color fillColor

    width: parent ? parent.width : 0
    height: 12

    Text {
        id: mountText
        textFormat: Text.PlainText

        anchors.verticalCenter: parent.verticalCenter
        width: Style.w(60)
        text: row.modelData.mount
        color: "#777777"
        font.pixelSize: 11
        elide: Text.ElideMiddle
    }

    Rectangle {
        anchors.left: mountText.right
        anchors.leftMargin: Style.s(8)
        anchors.right: sizeText.left
        anchors.rightMargin: Style.s(8)
        anchors.verticalCenter: parent.verticalCenter
        height: 6
        radius: 3
        color: "#2a2a2a"

        Rectangle {
            width: parent.width * Math.min(100, row.percent) / 100
            height: parent.height
            radius: 3
            color: row.fillColor
        }
    }

    Text {
        id: sizeText
        textFormat: Text.PlainText

        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Style.w(170)
        horizontalAlignment: Text.AlignRight
        text: SystemStats.formatBytes(row.modelData.used) + " / "
              + SystemStats.formatBytes(row.modelData.size) + " · "
              + SystemStats.formatBytes(row.modelData.available) + " free"
        color: "#777777"
        font.pixelSize: 11
        font.features: { "tnum": 1 }
    }
}
