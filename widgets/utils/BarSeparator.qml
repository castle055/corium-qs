import QtQuick
import QtQuick.Layouts
import "../../services"

// A thin vertical line between groups of bar widgets: 1 px, less than half
// the bar's height (14 px on the desktop's 34 px bar, 20 on the tablet's
// 48), with a little space either side (the widgets next to it bring their
// own padding).
Rectangle {
    Layout.alignment: Qt.AlignVCenter
    Layout.leftMargin: 4
    Layout.rightMargin: 4

    implicitWidth: 1
    implicitHeight: Host.desktop ? 14 : 20
    color: "#333333"
}
