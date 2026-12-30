import QtQuick
import QtQuick.Layouts
import "../../services"

// A small heading above a group of fields in a Sheet.
Text {
    textFormat: Text.PlainText
    Layout.fillWidth: true
    Layout.topMargin: Style.s(10)

    color: "#aaaaaa"
    font.pixelSize: 12
    font.bold: true
}
