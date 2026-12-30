import QtQuick
import QtQuick.Layouts
import "../utils"
import "../../services"

// A folder, as a full-width row: its name and what's in it. Tap to go in, ⋮
// for its editor.
Rectangle {
    id: root

    required property string directory
    required property string name
    // Passed to Notebooks.folderSummary, so empty folders aren't counted.
    property var contentDirs: null

    // "2 notebooks", "1 folder · 3 notebooks", "Empty"; "" until counted.
    property string summary: ""

    signal clicked()
    signal menuRequested()

    implicitHeight: Style.s(60)
    radius: Style.s(8)
    color: mouse.pressed ? "#303030" : "#222222"

    function countContents() {
        const dir = directory
        Notebooks.folderSummary(dir, contentDirs, (counts) => {
            // Gone (the listing changed) or reused for another folder.
            if (!root || dir !== root.directory)
                return
            const parts = []
            if (counts.folders > 0)
                parts.push(counts.folders + (counts.folders === 1 ? " folder" : " folders"))
            if (counts.notebooks > 0)
                parts.push(counts.notebooks + (counts.notebooks === 1 ? " notebook" : " notebooks"))
            const documents = Notebooks.describeDocuments(counts.documents)
            if (documents)
                parts.push(documents)
            root.summary = parts.length > 0 ? parts.join(" · ") : "Empty"
        })
    }

    onDirectoryChanged: countContents()
    onContentDirsChanged: countContents()
    Component.onCompleted: countContents()

    ClickArea {
        id: mouse

        anchors.fill: parent
        onClicked: root.clicked()
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: Style.s(18)
        anchors.rightMargin: Style.s(6)
        spacing: Style.s(14)

        Text {
            textFormat: Text.PlainText
            text: String.fromCodePoint(0xF07B)
            color: "white"
            font.pixelSize: Style.f(18)
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: root.name
                color: "white"
                font.pointSize: 13
                elide: Text.ElideRight
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.summary
                color: "#aaaaaa"
                font.pixelSize: 12
                elide: Text.ElideRight
            }
        }

        IconButton {
            visible: !Host.documentsReadOnly
            text: String.fromCodePoint(0xF01D9)
            onClicked: root.menuRequested()
        }
    }
}
