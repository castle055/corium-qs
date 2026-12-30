import Quickshell
import QtQuick
import "../../services"
import "../utils"

// One volume: its thumbnail with number, ⋮ and page-count badges, and its
// title underneath. Tapping opens it (or switches to its window if it's
// already open); the ⋮ badge, a right-click or a long press opens its editor.
// While it's opening it says so, and while it's open in Xournal++ it has an
// accent ring and a dot before its title.
Item {
    id: root

    required property string file_path
    required property date file_modified

    property int thumbnailWidth: 92
    property int thumbnailHeight: 129
    // For the Recent strip: a one-line title, then the notebook it's in.
    property bool showNotebook: false

    // undefined while it's being read, -1 if it couldn't be.
    property var page_count: undefined

    // The ⋮ badge, a right-click or a long press: open the volume's editor.
    signal menuRequested()

    readonly property string fileName: file_path.substring(file_path.lastIndexOf("/") + 1)
    readonly property bool isPdf: fileName.toLowerCase().endsWith(".pdf")

    readonly property var parts: Notebooks.parseVolumeName(fileName)
    readonly property bool untitled: parts.title === "Untitled"

    readonly property bool isOpen: Notebooks.openFiles[file_path] !== undefined
    readonly property bool opening: Notebooks.opening[file_path] !== undefined

    readonly property string notebookPath: file_path.substring(0, file_path.lastIndexOf("/"))
    readonly property var notebookMetadata: notebookInfo.item ? notebookInfo.item.metadata : null
    readonly property string notebookName: notebookMetadata?.name || notebookPath.substring(notebookPath.lastIndexOf("/") + 1)

    implicitWidth: thumbnailWidth
    implicitHeight: thumbnailHeight + 6 + captionMetrics.height * 2

    // Reread when the file changes, or when the delegate is reused for
    // another file.
    function refreshPageCount() {
        const path = file_path
        page_count = undefined
        Notebooks.getPageCount(path, (count) => {
            // Gone (scrolled out of the strip) or reused for another file.
            if (root && path === root.file_path)
                root.page_count = count
        })
    }

    // Path and time can change together; read once. (A Timer rather than
    // Qt.callLater, so nothing runs after the card is destroyed.)
    Timer {
        id: pageCountTimer
        interval: 0
        onTriggered: root.refreshPageCount()
    }

    onFile_pathChanged: pageCountTimer.restart()
    onFile_modifiedChanged: pageCountTimer.restart()
    Component.onCompleted: pageCountTimer.restart()

    FontMetrics {
        id: captionMetrics
        font: caption.font
    }

    HoverHandler {
        id: hover
    }

    Loader {
        id: notebookInfo

        active: root.showNotebook

        sourceComponent: Item {
            readonly property var metadata: marker.metadata

            NotebookMarker {
                id: marker
                directory: root.notebookPath
            }
        }
    }

    Item {
        id: thumbnail

        width: root.thumbnailWidth
        height: root.thumbnailHeight

        XoppThumbnail {
            xoppPath: root.file_path
            mTime: root.file_modified
            anchors.fill: parent
        }

        // Pressed
        Rectangle {
            anchors.fill: parent
            radius: 2
            color: "#40000000"
            visible: cardMouse.pressed || menuMouse.pressed
        }

        // Open in Xournal++ (accent ring), or hovered.
        Rectangle {
            anchors.fill: parent
            anchors.margins: root.isOpen ? -3 : 0
            color: "transparent"
            border.color: root.isOpen ? "#80bfff" : "#AAAAAA"
            border.width: root.isOpen ? 2 : 1
            radius: root.isOpen ? 5 : 2
            visible: root.isOpen || hover.hovered
        }

        Rectangle {
            color: "#99000000"
            radius: 4

            width: numberBadge.width + 10
            height: Style.s(20)

            x: Style.s(6)
            y: Style.s(6)

            visible: root.parts.number.length > 0

            Text {
                id: numberBadge
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: root.parts.number
                color: "white"
            }
        }

        Rectangle {
            color: "#99000000"
            radius: 4

            width: Style.s(22)
            height: Style.s(20)

            x: parent.width - width - 6
            y: Style.s(6)

            visible: !Host.documentsReadOnly

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: String.fromCodePoint(0xF01D9)
                color: "white"
                font.pixelSize: 14
            }
        }

        Rectangle {
            color: "#99000000"
            radius: 4

            width: pageCountBadge.width + 10
            height: Style.s(20)

            x: parent.width - width - 6
            y: parent.height - height - 6

            visible: !Notebooks.isNote(root.fileName)

            Text {
                id: pageCountBadge
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: (root.page_count === undefined ? "…" : root.page_count < 0 ? "?" : root.page_count)
                      + " " + String.fromCodePoint(root.isPdf ? 0xF1C1 : 0xF1032)
                color: root.page_count !== undefined && root.page_count < 0 ? "#ffaa00" : "white"
                font.bold: true
            }
        }

        // Launched, waiting for its window.
        Rectangle {
            anchors.fill: parent
            visible: root.opening
            radius: 2
            color: "#b3000000"

            Column {
                anchors.centerIn: parent
                spacing: Style.s(6)

                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String.fromCodePoint(0xF110)
                    color: "white"
                    font.pixelSize: Style.f(22)

                    RotationAnimator on rotation {
                        from: 0
                        to: 360
                        duration: 1000
                        loops: Animation.Infinite
                        running: root.opening
                    }
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: "Opening…"
                    color: "white"
                    font.pixelSize: 11
                }
            }
        }
    }

    Text {
        id: caption

        anchors.top: thumbnail.bottom
        anchors.topMargin: Style.s(6)
        width: root.thumbnailWidth

        // The dot says it's open, like the ring. The non-breaking space keeps
        // it on the title's first line.
        text: root.isOpen
              ? "<font color=\"#80bfff\">●</font>&nbsp;" + root.parts.title.replace(/&/g, "&amp;").replace(/</g, "&lt;")
              : root.parts.title
        textFormat: root.isOpen ? Text.StyledText : Text.PlainText
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        maximumLineCount: root.showNotebook ? 1 : 2
        elide: Text.ElideRight

        color: root.untitled ? "#777777" : "#DDDDDD"
        font.italic: root.untitled
        font.pointSize: 9
    }

    // Recent strip: the notebook's colour and name.
    Row {
        anchors.top: caption.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.showNotebook
        spacing: 4

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 8
            height: 8
            radius: 2
            color: root.notebookMetadata?.color || "#001115"
            border.width: 1
            border.color: "#666666"
        }

        Text {
            textFormat: Text.PlainText
            width: Math.min(implicitWidth, root.thumbnailWidth - 12)
            text: root.notebookName
            color: "#aaaaaa"
            font.pointSize: 9
            elide: Text.ElideRight
        }
    }

    ClickArea {
        id: cardMouse

        anchors.fill: parent
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: (mouse) => {
            if (mouse.button === Qt.RightButton)
                root.menuRequested()
            else
                Notebooks.open(root.file_path)
        }
        onPressAndHold: root.menuRequested()
    }

    // A finger-sized target around the ⋮ badge.
    ClickArea {
        id: menuMouse

        x: root.thumbnailWidth - Style.s(44)
        width: Style.s(44)
        height: Style.s(44)
        visible: !Host.documentsReadOnly
        onClicked: root.menuRequested()
    }

    // Full file name below the card, only when the caption is cut off.
    Timer {
        id: tooltipDelay
        interval: 500
        running: hover.hovered && caption.truncated
    }

    PopupWindow {
        anchor.item: root
        anchor.rect.x: (root.width - implicitWidth) / 2
        anchor.rect.y: root.height + 6

        visible: hover.hovered && caption.truncated && !tooltipDelay.running
        implicitWidth: tooltipText.implicitWidth + 2 * Style.s(10)
        implicitHeight: tooltipText.implicitHeight + 2 * Style.s(6)
        color: "transparent"

        Rectangle {
            anchors.fill: parent
            radius: Style.s(8)
            color: "#222222"

            Text {
                id: tooltipText
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: root.fileName
                color: "#CCCCCC"
                font.pointSize: 10
            }
        }
    }
}
