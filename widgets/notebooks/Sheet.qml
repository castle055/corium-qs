import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../utils"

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
        spacing: 8

        IconButton {
            text: String.fromCodePoint(0xF060)
            textSize: 16
            onClicked: sheet.closed()
        }

        Text {
            id: titleText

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
        anchors.topMargin: 8
        x: 16
        width: parent.width - 32
        height: visible ? errorText.implicitHeight + 20 : 0
        visible: sheet.error.length > 0
        radius: 10
        color: "#3a1a1a"

        Text {
            id: errorText

            anchors.centerIn: parent
            width: parent.width - 24
            text: sheet.error
            color: "#ff7777"
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }
    }

    Flickable {
        anchors.top: errorBanner.visible ? errorBanner.bottom : header.bottom
        anchors.topMargin: 8
        anchors.bottom: parent.bottom
        width: parent.width

        contentHeight: column.implicitHeight + 32
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        ScrollBar.vertical: ScrollBar {}

        ColumnLayout {
            id: column

            x: 16
            y: 8
            width: parent.width - 32
            spacing: 10
        }
    }
}
