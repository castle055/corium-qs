import Quickshell
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import "../utils"
import "../../services"

// One notebook: its name and a summary of what's in it, "+" for a new volume,
// ⋮ for its editor, and a strip of its volumes in natural order. The strip
// opens at the volume used most recently, and fades at an edge with more
// volumes beyond it.
Item {
    id: root

    required property string directory
    required property string name
    required property var metadata

    property string color: (metadata != null && metadata.color != null && metadata.color.length > 0) ? metadata.color : "#001115"
    property string template: (metadata != null && metadata.template != null && metadata.template.length > 0) ? metadata.template : "default"
    readonly property string displayName: (metadata != null && metadata.name != null && metadata.name.length > 0) ? metadata.name : name

    property int thumbnailWidth: 92
    property int thumbnailHeight: 129
    property int spacing: 8
    property int padding: 18

    // Outlined for a moment when search jumps to it.
    property bool highlighted: false

    // Open an editor: { kind: "notebook" | "volume" | "newVolume", … }.
    signal edit(var target)

    implicitHeight: previewBlock.height + 2 * padding

    FolderListModel {
        id: files

        folder: "file://" + root.directory
        showDirs: false
        showFiles: true
        nameFilters: Notebooks.documentNameFilters
        sortField: FolderListModel.Name
        sortCaseSensitive: false

        onStatusChanged: root.positionStrip()
    }

    // Bumped when rows change in place (a volume was saved), which `count`
    // alone doesn't show. Reading it makes `volumes` re-evaluate.
    property int generation: 0

    Connections {
        target: files

        function onDataChanged() { root.generation++ }
        function onModelReset() { root.generation++ }
        function onLayoutChanged() { root.generation++ }
    }

    // [{ path, name, modified }] in natural order ("2" before "10", case
    // ignored), which FolderListModel can't sort by.
    readonly property var volumes: {
        root.generation
        const result = []
        for (let i = 0; i < files.count; i++) {
            result.push({
                path: files.get(i, "filePath"),
                name: files.get(i, "fileName"),
                modified: files.get(i, "fileModified")
            })
        }
        return result.sort((a, b) => Notebooks.naturalCompare(a.name, b.name))
    }

    // "7 volumes · updated 2 h ago"
    readonly property string summary: {
        if (volumes.length === 0)
            return ""
        let latest = volumes[0].modified
        for (const volume of volumes) {
            if (volume.modified > latest)
                latest = volume.modified
        }
        return Notebooks.describeDocuments(volumes.map(volume => volume.name)) + " · updated " + Notebooks.relativeTime(latest)
    }

    onVolumesChanged: positionStrip()

    function nextVolumeNumber() {
        return Notebooks.nextVolumeNumber(volumes.map(volume => volume.name))
    }

    // The volume opened most recently, or else the one changed most recently.
    function mostRecentIndex() {
        for (const recent of Notebooks.recents) {
            const index = volumes.findIndex(volume => volume.path === recent)
            if (index >= 0)
                return index
        }
        let latest = 0
        for (let i = 1; i < volumes.length; i++) {
            if (volumes[i].modified > volumes[latest].modified)
                latest = i
        }
        return latest
    }

    // Once, when the listing has loaded; afterwards the strip stays where
    // it's been scrolled to.
    property bool positioned: false

    function positionStrip() {
        if (positioned || files.status !== FolderListModel.Ready || volumes.length === 0)
            return
        positioned = true
        positionTimer.restart()
    }

    // After the strip has laid out its delegates.
    Timer {
        id: positionTimer
        interval: 0
        onTriggered: strip.positionViewAtIndex(root.mostRecentIndex(), ListView.Center)
    }

    Timer {
        interval: 1500
        running: root.highlighted
        onTriggered: root.highlighted = false
    }

    Rectangle {
        anchors.fill: parent
        color: root.color
        radius: Style.s(8)
        border.width: root.highlighted ? 2 : 0
        border.color: "#80bfff"
    }

    ColumnLayout {
        id: previewBlock
        spacing: Style.s(12)
        width: root.width - 2*root.padding
        anchors.centerIn: parent

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            Text {
                textFormat: Text.PlainText
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 2
                text: String.fromCodePoint(0xF02D) + "  "
                color: "white"
                font.pointSize: 14
                font.family: "NotoSans Nerd Font Propo"
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: root.displayName
                    color: "white"
                    font.pointSize: 14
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
                text: String.fromCodePoint(0xF067)
                textSize: Style.f(18)
                onClicked: root.edit({
                    kind: "newVolume",
                    notebookPath: root.directory,
                    notebookName: root.displayName,
                    template: root.template,
                    nextNumber: root.nextVolumeNumber()
                })
            }

            // Overhangs into the card's padding, so it lines up with the
            // thumbnails' edge.
            IconButton {
                visible: !Host.documentsReadOnly
                Layout.rightMargin: Style.s(-10)
                text: String.fromCodePoint(0xF01D9)
                onClicked: root.edit({ kind: "notebook", path: root.directory, metadata: root.metadata ?? {} })
            }
        }

        Item {
            Layout.fillWidth: true
            implicitHeight: root.volumes.length > 0 ? strip.height : emptyText.implicitHeight

            FontMetrics {
                id: captionMetrics
                font.pointSize: 9
            }

            ListView {
                id: strip

                width: parent.width
                height: root.thumbnailHeight + 6 + captionMetrics.height * 2
                visible: root.volumes.length > 0

                orientation: ListView.Horizontal
                spacing: root.spacing
                boundsBehavior: Flickable.StopAtBounds

                model: ScriptModel {
                    values: root.volumes
                    objectProp: "path"
                }

                delegate: NotebookVolumeCard {
                    required property var modelData

                    file_path: modelData.path
                    file_modified: modelData.modified

                    thumbnailWidth: root.thumbnailWidth
                    thumbnailHeight: root.thumbnailHeight

                    onMenuRequested: root.edit({ kind: "volume", path: modelData.path })
                }
            }

            EdgeFade {
                anchors.left: strip.left
                height: strip.height
                visible: strip.visible && !strip.atXBeginning
                fadeColor: root.color
            }

            EdgeFade {
                anchors.right: strip.right
                height: strip.height
                visible: strip.visible && !strip.atXEnd
                fadeColor: root.color
                rightEdge: true
            }

            Text {
                id: emptyText
                textFormat: Text.PlainText

                width: parent.width
                visible: root.volumes.length === 0
                text: Host.documentsReadOnly ? "Nothing here yet." : "No volumes yet. Tap + to start one."
                color: "#aaaaaa"
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
        }
    }
}
