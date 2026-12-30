import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../utils"
import "../../services"

// A Markdown note, as a full-width row: its first heading (or its file name),
// when it changed and the start of its text. Tap to preview it, the pencil to
// edit it in nvim.
Rectangle {
    id: root

    required property string path
    required property date modified

    readonly property string fileName: path.substring(path.lastIndexOf("/") + 1)
    readonly property var summary: noteFile.loaded ? Notebooks.noteSummary(noteFile.text()) : null
    readonly property string title: summary?.heading || Notebooks.parseVolumeName(fileName).title

    implicitHeight: Style.s(64)
    radius: Style.s(8)
    color: mouse.pressed ? "#303030" : mouse.containsMouse ? "#262626" : "#1c1c1c"

    FileView {
        id: noteFile
        path: root.path
        watchChanges: true
        onFileChanged: reload()
    }

    MouseArea {
        id: mouse

        anchors.fill: parent
        hoverEnabled: true
        onClicked: Notebooks.open(root.path)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.s(16)
        anchors.rightMargin: Style.s(6)
        spacing: Style.s(14)

        Text {
            textFormat: Text.PlainText
            text: String.fromCodePoint(0xF0354)   // language-markdown
            color: "#aaaaaa"
            font.pixelSize: Style.f(18)
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.title
                color: "white"
                font.pointSize: 12
                elide: Text.ElideRight
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: Notebooks.relativeTime(root.modified)
                      + (root.summary?.excerpt ? " · " + root.summary.excerpt : "")
                color: "#aaaaaa"
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        IconButton {
            text: String.fromCodePoint(0xF03EB)   // pencil
            onClicked: Notebooks.editNote(root.path)
        }
    }
}
