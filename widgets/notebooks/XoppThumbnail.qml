import QtQuick
import "../../services"

// A volume's first page, from Xournalpp.generateThumbnail. Until it's ready
// it shows a blank page with the file type's icon; if it can't be made, the
// same page with a warning sign, and `error` says why.
Item {
    id: root

    required property string xoppPath
    required property date mTime

    readonly property bool ready: image.status === Image.Ready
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
        if (!path || isNaN(time.getTime()))
            return
        Xournalpp.generateThumbnail(path, time, (thumbnailPath, problem) => {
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
            anchors.centerIn: parent
            text: String.fromCodePoint(root.error ? 0xF071
                                       : root.xoppPath.toLowerCase().endsWith(".pdf") ? 0xF1C1
                                       : 0xF040)
            color: root.error ? "#ffaa00" : "#777777"
            font.pixelSize: 24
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
