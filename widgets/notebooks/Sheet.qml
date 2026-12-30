import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../utils"
import "../../services"

// A page that covers the notebook browser while something is being edited or
// created. Children go in a scrolling column (use Layout.fillWidth); `error`
// is shown in a banner under the title.
Rectangle {
    id: sheet

    property alias title: titleText.text
    property string error: ""
    default property alias content: column.data

    signal closed()

    color: "black"

    // Keep taps from reaching the browser underneath.
    MouseArea {
        anchors.fill: parent
    }

    RowLayout {
        id: header

        width: parent.width
        spacing: Style.s(8)

        IconButton {
            text: String.fromCodePoint(0xF060)
            textSize: Style.f(16)
            onClicked: sheet.closed()
        }

        Text {
            id: titleText
            textFormat: Text.PlainText

            Layout.fillWidth: true
            color: "white"
            font.pointSize: 18
            font.bold: true
            elide: Text.ElideRight
        }
    }

    Rectangle {
        id: errorBanner

        anchors.top: header.bottom
        anchors.topMargin: Style.s(8)
        x: Style.s(16)
        width: parent.width - 2 * Style.s(16)
        height: visible ? errorText.implicitHeight + 20 : 0
        visible: sheet.error.length > 0
        radius: Style.radius
        color: "#3a1a1a"

        Text {
            id: errorText
            textFormat: Text.PlainText

            anchors.centerIn: parent
            width: parent.width - 2 * Style.s(12)
            text: sheet.error
            color: "#ff7777"
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }
    }

    Flickable {
        anchors.top: errorBanner.visible ? errorBanner.bottom : header.bottom
        anchors.topMargin: Style.s(8)
        anchors.bottom: parent.bottom
        width: parent.width

        contentHeight: column.implicitHeight + 2 * Style.s(16)
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ScrollBar.vertical: ScrollBar {}

        ColumnLayout {
            id: column

            x: Style.s(16)
            y: Style.s(8)
            width: parent.width - 2 * Style.s(16)
            spacing: Style.s(10)
        }
    }
}
