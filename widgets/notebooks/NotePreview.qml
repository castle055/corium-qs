import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../utils"
import "../../services"

// A Markdown note, rendered in the browser (desktop). Obsidian syntax is
// turned into plain Markdown first (Notebooks.noteToBlocks): [[links]] open
// the note they name here, other links open in their app, and embedded
// images are found by file name anywhere under the root, as Obsidian does,
// and Mermaid diagrams are rendered with mermaid-cli when it's installed.
// "Edit" opens the note in nvim. It rereads the file when it changes, so
// edits show up.
Rectangle {
    id: root

    required property string path
    required property string basePath

    signal closed()

    readonly property string fileName: path.substring(path.lastIndexOf("/") + 1)
    readonly property string dir: path.substring(0, path.lastIndexOf("/"))
    readonly property string text: noteFile.loaded ? noteFile.text() : ""
    readonly property string title: Notebooks.noteSummary(text).heading || Notebooks.parseVolumeName(fileName).title

    // Notes visited through links, to go back to; the first is where it started.
    property var trail: []
    property string message: ""

    readonly property var blocks: Notebooks.noteToBlocks(text)
    // From Notebooks.listImages, once per preview.
    property var images: null

    Component.onCompleted: Notebooks.listImages(basePath, (found) => {
        if (root)
            root.images = found
    })

    // Where an embedded image is: by file name under the root, or else
    // relative to the note.
    function imagePath(name) {
        const fileName = name.substring(name.lastIndexOf("/") + 1).toLowerCase()
        if (images && images[fileName])
            return images[fileName]
        return name.startsWith("/") ? name : dir + "/" + name
    }

    color: "black"

    function goTo(notePath) {
        trail = [...trail, path]
        path = notePath
        flick.contentY = 0
    }

    function back() {
        if (trail.length === 0) {
            closed()
            return
        }
        path = trail[trail.length - 1]
        trail = trail.slice(0, -1)
        flick.contentY = 0
    }

    function follow(link) {
        message = ""
        if (link.startsWith("note:")) {
            const name = decodeURIComponent(link.substring(5))
            if (!name)
                return
            Notebooks.findNote(basePath, name, path, (found) => {
                if (!root)
                    return
                if (found)
                    root.goTo(found)
                else
                    root.message = "There's no note called “" + name + "”."
            })
        } else if (/^[a-z][a-z0-9+.-]*:/i.test(link)) {
            Qt.openUrlExternally(link)
        } else {
            // A relative link: a note opens here, anything else in its app.
            const target = decodeURIComponent(link.split("#")[0])
            if (!target)
                return
            const full = target.startsWith("/") ? target : dir + "/" + target
            if (Notebooks.isNote(full))
                goTo(full)
            else
                Qt.openUrlExternally("file://" + full)
        }
    }

    FileView {
        id: noteFile
        path: root.path
        watchChanges: true
        onFileChanged: reload()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        RowLayout {
            Layout.fillWidth: true
            Layout.rightMargin: Style.s(12)
            spacing: 0

            IconButton {
                text: String.fromCodePoint(0xF060)
                textSize: Style.f(18)
                onClicked: root.back()
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.leftMargin: Style.s(8)
                spacing: 0

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: root.title
                    color: "white"
                    font.pointSize: 16
                    font.bold: true
                    elide: Text.ElideRight
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    // Where it is, from the root.
                    text: root.dir.startsWith(root.basePath)
                          ? root.dir.substring(root.basePath.length + 1).split("/").filter(p => p).join(" › ") || "Notes"
                          : root.dir
                    color: "#777777"
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }

            ActionButton {
                primary: true
                text: String.fromCodePoint(0xF03EB) + "  Edit"
                onClicked: Notebooks.editNote(root.path)
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: Style.s(8)
            implicitHeight: 1
            color: "#262626"
        }

        Flickable {
            id: flick

            Layout.fillWidth: true
            Layout.fillHeight: true

            contentHeight: body.implicitHeight + 2 * Style.s(20)
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ScrollBar.vertical: ScrollBar {}

            Column {
                id: body

                x: Style.s(20)
                y: Style.s(16)
                width: flick.width - 2 * Style.s(20)
                spacing: Style.s(12)

                Repeater {
                    model: root.blocks

                    delegate: Item {
                        id: block

                        required property var modelData

                        width: body.width
                        height: modelData.kind === "image" ? image.height
                              : modelData.kind === "mermaid" ? diagramLoader.height
                              : markdown.implicitHeight

                        Loader {
                            id: diagramLoader

                            width: parent.width
                            height: item ? item.implicitHeight : 0
                            active: block.modelData.kind === "mermaid"

                            sourceComponent: MermaidDiagram {
                                width: body.width
                                source: block.modelData.source
                            }
                        }

                        Text {
                            id: markdown

                            width: parent.width
                            visible: block.modelData.kind === "markdown"
                            text: visible ? block.modelData.text : ""
                            textFormat: Text.MarkdownText
                            baseUrl: "file://" + root.dir + "/"
                            wrapMode: Text.Wrap
                            color: "#dddddd"
                            linkColor: "#80bfff"
                            font.pixelSize: 14
                            lineHeight: 1.15

                            onLinkActivated: (link) => root.follow(link)

                            HoverHandler {
                                cursorShape: markdown.hoveredLink ? Qt.PointingHandCursor : Qt.ArrowCursor
                            }
                        }

                        // Never wider than the page, never blown up.
                        Image {
                            id: image

                            visible: block.modelData.kind === "image"
                            // Once the images have been listed.
                            source: visible && root.images ? "file://" + root.imagePath(block.modelData.name) : ""
                            width: status === Image.Ready ? Math.min(sourceSize.width, body.width) : body.width
                            height: status === Image.Ready ? width * sourceSize.height / Math.max(1, sourceSize.width)
                                                           : missing.implicitHeight
                            fillMode: Image.PreserveAspectFit
                            asynchronous: true

                            Text {
                                id: missing
                                textFormat: Text.PlainText

                                visible: image.status !== Image.Ready
                                text: (image.status === Image.Error ? "Image not found: " : "Loading ")
                                      + block.modelData.name
                                color: "#777777"
                                font.pixelSize: 13
                                font.italic: true
                            }
                        }
                    }
                }
            }

            Text {
                textFormat: Text.PlainText
                x: Style.s(20)
                y: Style.s(16)
                visible: noteFile.loaded && root.text.trim().length === 0
                text: "This note is empty."
                color: "#777777"
                font.pixelSize: 13
            }
        }
    }

    // A link that went nowhere; tap to dismiss.
    Rectangle {
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Style.s(12)
        height: messageText.implicitHeight + 2 * Style.s(12)
        visible: root.message.length > 0
        radius: Style.radius
        color: "#303030"

        Text {
            id: messageText
            textFormat: Text.PlainText

            anchors.centerIn: parent
            width: parent.width - 2 * Style.s(14)
            text: root.message
            color: "white"
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }

        ClickArea {
            anchors.fill: parent
            onClicked: root.message = ""
        }
    }

    // A ```mermaid block: the rendered diagram (Notebooks.renderMermaid, at
    // its natural size but never wider than the page), or, while rendering or
    // if it can't be, its source as code.
    component MermaidDiagram: Item {
        id: diagram

        required property string source
        property string pngPath: ""
        // "" while rendering, "missing" without mmdc, else what went wrong.
        property string problem: ""
        property bool rendering: true

        implicitHeight: pngPath && picture.status === Image.Ready ? picture.height : fallback.implicitHeight

        Component.onCompleted: Notebooks.renderMermaid(source, (path, problem) => {
            if (!diagram)
                return
            diagram.rendering = false
            diagram.problem = problem
            diagram.pngPath = path
        })

        Image {
            id: picture

            visible: diagram.pngPath.length > 0 && status === Image.Ready
            source: diagram.pngPath ? "file://" + diagram.pngPath : ""
            // Rendered at 2×.
            width: status === Image.Ready ? Math.min(sourceSize.width / 2, diagram.width) : 0
            height: status === Image.Ready ? width * sourceSize.height / Math.max(1, sourceSize.width) : 0
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
            mipmap: true
        }

        Column {
            id: fallback

            width: parent.width
            visible: !picture.visible
            spacing: Style.s(6)

            Text {
                textFormat: Text.PlainText
                width: parent.width
                text: diagram.rendering ? "Rendering diagram…"
                      : diagram.problem === "missing"
                        ? "Mermaid diagram. Install mermaid-cli (mmdc) to see it drawn."
                        : "This diagram couldn't be drawn: " + diagram.problem
                color: diagram.rendering || diagram.problem === "missing" ? "#777777" : "#ffaa00"
                font.pixelSize: 12
                font.italic: true
                wrapMode: Text.Wrap
            }

            Text {
                width: parent.width
                visible: !diagram.rendering
                text: "```\n" + diagram.source + "\n```"
                textFormat: Text.MarkdownText
                color: "#dddddd"
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
        }
    }
}
