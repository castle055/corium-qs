import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../services"
import "../utils"

// What matches `query` in `index` (from Notebooks.buildIndex): notebooks and
// folders (tap to go there) and volumes (tap to open). Every word of the
// query has to appear in something's name or in the names of the notebook
// and folders it's in, so "aero theory" finds the Theory notebooks under the
// Aerodynamics folders.
Flickable {
    id: results

    property var index: null
    property string query: ""
    // Where to search the text of Markdown notes (when notes are shown).
    property string basePath: ""

    signal openVolume(string path)
    signal goToFolder(string path)
    signal goToNotebook(string path)

    readonly property var terms: query.toLowerCase().split(/\s+/).filter(term => term.length > 0)

    function matching(entries) {
        if (!entries || terms.length === 0)
            return []
        return entries.filter(entry => terms.every(term => entry.keys.includes(term)))
    }

    readonly property var notebooks: matching(index?.notebooks)
    readonly property var folders: matching(index?.folders)
    // Volumes whose own title matches first, then those found by their
    // notebook or folders.
    readonly property var volumes: {
        const found = matching(index?.volumes)
        const inTitle = volume => terms.every(term => volume.title.toLowerCase().includes(term))
        return found.filter(inTitle).concat(found.filter(volume => !inTitle(volume))).slice(0, 50)
    }

    // Notes whose text matches, from Notebooks.searchNotes, leaving out the
    // ones already listed by name: [{ path, line }].
    property var textMatches: []
    readonly property bool searchesText: Host.documentExtensions.includes("md") && basePath.length > 0

    onTermsChanged: {
        textMatches = []
        if (searchesText)
            textSearchDelay.restart()
    }

    Timer {
        id: textSearchDelay
        interval: 300
        onTriggered: {
            const terms = results.terms
            Notebooks.searchNotes(results.basePath, terms, (found) => {
                // Gone, or the query changed meanwhile.
                if (!results || terms.join(" ") !== results.terms.join(" "))
                    return
                const listed = new Set(results.volumes.map(volume => volume.path))
                results.textMatches = found.filter(match => !listed.has(match.path))
            })
        }
    }

    // Enter in the search field: the first result shown.
    function activateFirst() {
        if (notebooks.length > 0)
            goToNotebook(notebooks[0].path)
        else if (folders.length > 0)
            goToFolder(folders[0].path)
        else if (volumes.length > 0)
            openVolume(volumes[0].path)
        else if (textMatches.length > 0)
            openVolume(textMatches[0].path)
    }

    contentHeight: column.implicitHeight + 2 * Style.s(10)
    boundsBehavior: Flickable.StopAtBounds
    clip: true

    ScrollBar.vertical: ScrollBar {}

    ColumnLayout {
        id: column

        x: Style.s(10)
        y: Style.s(10)
        width: results.width - 2 * Style.s(10)
        spacing: Style.s(8)

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: results.terms.length === 0 || results.index === null
                     || results.notebooks.length + results.folders.length + results.volumes.length
                        + results.textMatches.length === 0
            text: results.terms.length === 0
                  ? (results.searchesText ? "Type to search names, and the text of notes."
                                          : "Type to search notebook, folder and volume names.")
                  : results.index === null ? "Searching…"
                  : "Nothing matches “" + results.query.trim() + "”."
            color: "#aaaaaa"
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }

        SectionLabel {
            visible: results.notebooks.length > 0
            text: "Notebooks"
        }

        Repeater {
            model: results.notebooks

            delegate: ResultRow {
                required property var modelData

                icon: String.fromCodePoint(0xF02D)
                swatch: modelData.color
                title: modelData.name
                subtitle: modelData.place || "Notebooks"
                onClicked: results.goToNotebook(modelData.path)
            }
        }

        SectionLabel {
            visible: results.folders.length > 0
            text: "Folders"
        }

        Repeater {
            model: results.folders

            delegate: ResultRow {
                required property var modelData

                icon: String.fromCodePoint(0xF07B)
                title: modelData.name
                subtitle: modelData.place || "Notebooks"
                onClicked: results.goToFolder(modelData.path)
            }
        }

        SectionLabel {
            visible: results.volumes.length > 0
            text: Host.documentExtensions.includes("xopp") ? "Volumes" : "Files"
        }

        Repeater {
            model: results.volumes

            delegate: ResultRow {
                required property var modelData

                readonly property bool isOpen: Notebooks.openFiles[modelData.path] !== undefined
                readonly property bool opening: Notebooks.opening[modelData.path] !== undefined

                volumePath: modelData.path
                volumeModified: modelData.modified
                swatch: modelData.notebookColor
                title: (modelData.number ? modelData.number + " · " : "") + modelData.title
                subtitle: opening ? "Opening…"
                          : isOpen ? "Open in Xournal++ · " + modelData.notebookName
                          : modelData.notebookName + (modelData.place ? " · " + modelData.place : "")
                subtitleColor: opening || isOpen ? "#80bfff" : "#aaaaaa"
                onClicked: results.openVolume(modelData.path)
            }
        }

        SectionLabel {
            visible: results.textMatches.length > 0
            text: "In note text"
        }

        Repeater {
            model: results.textMatches

            delegate: ResultRow {
                required property var modelData

                readonly property string fileName: modelData.path.substring(modelData.path.lastIndexOf("/") + 1)

                icon: String.fromCodePoint(0xF0354)
                title: Notebooks.parseVolumeName(fileName).title
                subtitle: modelData.line.replace(/^[#>*\-\s]+/, "")
                onClicked: results.openVolume(modelData.path)
            }
        }
    }

    // A tappable result: an icon (or a volume's thumbnail), its name, and
    // where it is, with the notebook's colour.
    component ResultRow: Rectangle {
        id: row

        property string icon: ""
        property string volumePath: ""
        readonly property bool isNote: Notebooks.isNote(volumePath)
        property date volumeModified
        property string swatch: ""
        property string title
        property string subtitle
        property color subtitleColor: "#aaaaaa"

        signal clicked()

        Layout.fillWidth: true
        implicitHeight: volumePath && !isNote ? Style.s(68) : Style.s(56)
        radius: Style.radius
        color: rowMouse.pressed ? "#303030" : "#1c1c1c"

        ClickArea {
            id: rowMouse

            anchors.fill: parent
            onClicked: row.clicked()
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.s(12)
            anchors.rightMargin: Style.s(12)
            spacing: Style.s(12)

            Text {
                textFormat: Text.PlainText
                visible: !row.volumePath || row.isNote
                Layout.preferredWidth: Style.s(24)
                horizontalAlignment: Text.AlignHCenter
                text: row.isNote ? String.fromCodePoint(0xF0354) : row.icon
                color: "white"
                font.pixelSize: Style.f(18)
                font.family: "NotoSans Nerd Font Propo"
            }

            XoppThumbnail {
                visible: row.volumePath.length > 0 && !row.isNote
                Layout.preferredWidth: Style.s(36)
                Layout.preferredHeight: Style.s(50)
                xoppPath: row.volumePath
                mTime: row.volumeModified
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    text: row.title
                    color: "white"
                    font.pixelSize: 14
                    elide: Text.ElideRight
                }

                RowLayout {
                    Layout.fillWidth: true
                    spacing: Style.s(6)

                    Rectangle {
                        visible: row.swatch.length > 0
                        width: 8
                        height: 8
                        radius: 2
                        color: row.swatch || "transparent"
                        border.width: 1
                        border.color: "#666666"
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: row.subtitle
                        color: row.subtitleColor
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }
            }
        }
    }
}
