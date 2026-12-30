import QtQuick
import Quickshell.Io
import "../../services"

// A volume's first page, from Notebooks.generateThumbnail. Until it's ready
// it shows a blank page with the file type's icon; if it can't be made, the
// same page with a warning sign, and `error` says why. A Markdown note shows
// the start of its text instead.
Item {
    id: root

    required property string xoppPath
    required property date mTime

    readonly property bool isNote: Notebooks.isNote(xoppPath)
    readonly property bool ready: isNote || image.status === Image.Ready
    property string error: ""

    // The file whose thumbnail the image shows, so a new file (a reused
    // delegate) clears it instead of showing the old one while loading.
    property string shownPath: ""

    function refresh() {
        const path = xoppPath
        const time = mTime
        error = ""
        if (path !== shownPath) {
            image.source = ""
            shownPath = path
        }
        if (!path || isNaN(time.getTime()) || isNote)
            return
        Notebooks.generateThumbnail(path, time, (thumbnailPath, problem) => {
            // Gone, or a newer request has taken over.
            if (!root || path !== root.xoppPath || time.getTime() !== root.mTime.getTime())
                return
            if (problem) {
                root.error = problem
                return
            }
            image.source = ""
            image.source = "file://" + thumbnailPath
        })
    }

    // Path and time can change together (a reused delegate); refresh once.
    // A Timer rather than Qt.callLater, so nothing runs after destruction.
    Timer {
        id: refreshTimer
        interval: 0
        onTriggered: root.refresh()
    }

    onXoppPathChanged: refreshTimer.restart()
    onMTimeChanged: refreshTimer.restart()
    Component.onCompleted: refreshTimer.restart()

    Rectangle {
        anchors.fill: parent
        visible: !root.ready
        radius: 2
        color: "#1affffff"
        border.width: 1
        border.color: "#26ffffff"

        Text {
            textFormat: Text.PlainText
            anchors.centerIn: parent
            text: String.fromCodePoint(root.error ? 0xF071
                                       : root.xoppPath.toLowerCase().endsWith(".pdf") ? 0xF1C1
                                       : 0xF040)
            color: root.error ? "#ffaa00" : "#777777"
            font.pixelSize: 24
        }
    }

    // Notes: a dark page with the heading and the first lines.
    Rectangle {
        anchors.fill: parent
        visible: root.isNote
        radius: 2
        color: "#1c1c1c"
        border.width: 1
        border.color: "#303030"
        clip: true

        FileView {
            id: noteFile
            path: root.isNote ? root.xoppPath : ""
            watchChanges: true
            onFileChanged: reload()
        }

        readonly property var summary: root.isNote && noteFile.loaded ? Notebooks.noteSummary(noteFile.text()) : null

        Column {
            x: 6
            y: 6
            width: parent.width - 12
            spacing: 3

            Text {
                textFormat: Text.PlainText
                width: parent.width
                visible: text.length > 0
                text: parent.parent.summary?.heading ?? ""
                color: "white"
                font.pixelSize: Math.max(7, root.width / 10)
                font.bold: true
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
            }

            Text {
                textFormat: Text.PlainText
                width: parent.width
                text: parent.parent.summary?.excerpt ?? ""
                color: "#999999"
                font.pixelSize: Math.max(6, root.width / 14)
                wrapMode: Text.Wrap
                lineHeight: 1.1
                maximumLineCount: Math.max(1, Math.floor(root.height / Math.max(6, root.width / 14) / 1.3) - 2)
                elide: Text.ElideRight
            }
        }

        Text {
            textFormat: Text.PlainText
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: 4
            text: String.fromCodePoint(0xF0354)   // language-markdown
            color: "#555555"
            font.pixelSize: Math.max(8, root.width / 8)
        }
    }

    Image {
        id: image

        anchors.fill: parent

        fillMode: Image.PreserveAspectFit
        asynchronous: true
        cache: false

        visible: status === Image.Ready

        onStatusChanged: {
            if (status === Image.Error)
                root.error = "The thumbnail image can't be read."
        }
    }
}
