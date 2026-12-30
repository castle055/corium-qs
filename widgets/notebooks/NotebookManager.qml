import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import "../utils"
import "../../services"

Item {
    id: root

    required property string basePath

    property string currentPath: basePath
    property bool canGoBack: currentPath != basePath && currentPath.startsWith(basePath)
    readonly property bool atRoot: currentPath === basePath

    // What the editor page over the browser is for:
    //   { kind: "notebook", path, metadata }     NotebookEditor
    //   { kind: "newNotebook", parent }          NotebookEditor
    //   { kind: "volume", path }                 VolumeEditor
    //   { kind: "newVolume", notebookPath, notebookName, template, nextNumber }   NewVolumeEditor
    //   { kind: "folder", path }                 FolderEditor
    //   { kind: "newFolder", parent }            FolderEditor
    // `editing` is kept after closing so the closing editor's bindings to it
    // don't break; `editorOpen` says whether it's showing.
    property var editing: null
    property bool editorOpen: false

    // While searching, the results replace the browser. The index is built
    // each time a search starts, so it's never out of date.
    property bool searching: false
    property var searchIndex: null

    // From Notebooks.listContentDirs: the folders worth showing, or null for all.
    property var contentDirs: null

    // Whether the popup is open; only then does it answer Notebooks.noteRequested
    // (there's a browser per screen).
    property bool active: false

    // The Markdown note being previewed over the browser, or "".
    property string notePath: ""

    function openNote(path) {
        notePath = path
    }

    function closeNote() {
        notePath = ""
    }

    // When the popup opens: Recent, and which folders have documents.
    function refresh() {
        Notebooks.refreshRecents()
        Notebooks.listContentDirs(basePath, (dirs) => root.contentDirs = dirs)
    }

    function openEditor(target) {
        if (Host.documentsReadOnly)
            return
        editing = target
        editorOpen = true
    }

    function closeEditor() {
        editorOpen = false
    }

    function startSearch() {
        searching = true
        searchIndex = null
        searchField.text = ""
        searchField.forceActiveFocus()
        Notebooks.buildIndex(basePath, (index) => root.searchIndex = index)
    }

    function stopSearch() {
        searching = false
        searchField.text = ""
        searchIndex = null
    }

    // Back to the browser, for when the popup closes.
    function reset() {
        closeNote()
        closeEditor()
        stopSearch()
    }

    function goTo(dir) {
        currentPath = dir
        browser.contentY = 0
    }

    function showMessage(text) {
        message.text = text
        messageTimer.restart()
    }

    Connections {
        target: Notebooks

        function onNoteRequested(path) {
            if (root.active)
                root.openNote(path)
        }

        function onOpenTimedOut(path) {
            root.showMessage("Xournal++ hasn't opened “" + path.substring(path.lastIndexOf("/") + 1)
                             + "”. If it doesn't appear, check that xournalpp is installed.")
        }
    }

    ColumnLayout {
        anchors.fill: parent

        RowLayout {
            Layout.fillWidth: true
            spacing: 0

            IconButton {
                visible: !root.searching
                enabled: root.canGoBack
                text: String.fromCodePoint(0xF060)
                textSize: Style.f(18)
                onClicked: root.goTo(root.currentPath.substring(0, root.currentPath.lastIndexOf("/")))
            }

            IconButton {
                visible: !root.searching
                enabled: root.canGoBack
                text: String.fromCodePoint(0xF015)
                textSize: Style.f(18)
                onClicked: root.goTo(root.basePath)
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                Layout.leftMargin: Style.s(8)
                visible: !root.searching
                color: "white"
                text: root.currentPath.substring(root.currentPath.lastIndexOf("/") + 1)
                font.pointSize: 18
                font.bold: true
                elide: Text.ElideRight
            }

            IconButton {
                visible: !root.searching
                text: String.fromCodePoint(0xF002)
                textSize: Style.f(18)
                onClicked: root.startSearch()
            }

            IconButton {
                visible: root.searching
                text: String.fromCodePoint(0xF060)
                textSize: Style.f(18)
                onClicked: root.stopSearch()
            }

            InputField {
                id: searchField

                Layout.fillWidth: true
                Layout.rightMargin: Style.s(10)
                visible: root.searching
                placeholderText: Host.documentsAnywhere ? "Search folders, notebooks and files"
                                                         : "Search notebooks and volumes"

                Keys.onEscapePressed: root.stopSearch()
                onAccepted: results.activateFirst()
            }
        }

        Flickable {
            id: browser

            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: !root.searching

            contentHeight: browserContent.implicitHeight + 2 * Style.s(10)
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            clip: true

            ScrollBar.vertical: ScrollBar {}

            Column {
                id: browserContent

                x: Style.s(10)
                y: Style.s(10)
                width: browser.width - 2 * Style.s(10)
                spacing: Style.s(16)

                RecentStrip {
                    width: parent.width
                    visible: root.atRoot && Notebooks.recentVolumes.length > 0
                    onEdit: (target) => root.openEditor(target)
                }

                NotebookDirView {
                    id: dirView

                    width: parent.width
                    directory: root.currentPath
                    contentDirs: root.contentDirs
                    onChangeDir: (dir) => root.goTo(dir)
                    onEdit: (target) => root.openEditor(target)
                    onFocusAt: (y) => {
                        const top = y + dirView.y + browserContent.y - 10
                        browser.contentY = Math.max(0, Math.min(top, browser.contentHeight - browser.height))
                    }
                }
            }
        }

        SearchResults {
            id: results

            Layout.fillWidth: true
            Layout.fillHeight: true
            visible: root.searching

            index: root.searchIndex
            query: searchField.text
            basePath: root.basePath

            onOpenVolume: (path) => Notebooks.open(path)
            onGoToFolder: (path) => {
                root.stopSearch()
                root.goTo(path)
            }
            onGoToNotebook: (path) => {
                root.stopSearch()
                root.goTo(path.substring(0, path.lastIndexOf("/")))
                dirView.focusPath = path
            }
        }

        // New things go in the folder being shown.
        Rectangle {
            id: footer

            Layout.fillWidth: true
            visible: !Host.documentsReadOnly
            implicitHeight: Style.s(68)
            color: "black"

            Rectangle {
                width: parent.width
                height: 1
                color: "#262626"
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: Style.s(12)
                spacing: Style.s(8)

                ActionButton {
                    // Equal halves, whatever the labels' widths.
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: String.fromCodePoint(0xF02D) + "  New notebook"
                    onClicked: root.openEditor({ kind: "newNotebook", parent: root.currentPath })
                }

                ActionButton {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    text: String.fromCodePoint(0xF07B) + "  New folder"
                    onClicked: root.openEditor({ kind: "newFolder", parent: root.currentPath })
                }
            }
        }
    }

    // A short message above the footer; tap to dismiss.
    Rectangle {
        id: message

        property alias text: messageText.text

        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Style.s(12)
        anchors.bottomMargin: (footer.visible ? footer.height : 0) + 12
        height: messageText.implicitHeight + 2 * Style.s(12)
        visible: text.length > 0
        radius: Style.radius
        color: "#303030"

        Text {
            id: messageText
            textFormat: Text.PlainText

            anchors.centerIn: parent
            width: parent.width - 2 * Style.s(14)
            color: "white"
            font.pixelSize: 13
            wrapMode: Text.Wrap
        }

        ClickArea {
            anchors.fill: parent
            onClicked: message.text = ""
        }

        Timer {
            id: messageTimer
            interval: 8000
            onTriggered: message.text = ""
        }
    }

    Loader {
        anchors.fill: parent
        active: root.editorOpen

        sourceComponent: {
            switch (root.editing?.kind) {
            case "notebook":
            case "newNotebook":
                return notebookEditor
            case "volume":
                return volumeEditor
            case "newVolume":
                return newVolumeEditor
            case "folder":
            case "newFolder":
                return folderEditor
            }
            return null
        }
    }

    Component {
        id: notebookEditor

        NotebookEditor {
            target: root.editing
            basePath: root.basePath
            onClosed: root.closeEditor()
        }
    }

    Component {
        id: volumeEditor

        VolumeEditor {
            target: root.editing
            basePath: root.basePath
            onClosed: root.closeEditor()
        }
    }

    Component {
        id: newVolumeEditor

        NewVolumeEditor {
            target: root.editing
            basePath: root.basePath
            onClosed: root.closeEditor()
        }
    }

    Component {
        id: folderEditor

        FolderEditor {
            target: root.editing
            basePath: root.basePath
            onClosed: root.closeEditor()
        }
    }

    // A note's preview, over everything.
    Loader {
        anchors.fill: parent
        active: root.notePath !== ""

        sourceComponent: NotePreview {
            path: root.notePath
            basePath: root.basePath
            onClosed: root.closeNote()
        }
    }
}
