import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import "../../services"

Item {
    id: root

    required property string directory
    // From Notebooks.listContentDirs: only these folders are listed (null: all).
    property var contentDirs: null

    property int thumbnailWidth: 92
    property int thumbnailHeight: 48

    signal changeDir(dir: string)
    // Open an editor for a folder, notebook or volume; see NotebookManager.
    signal edit(var target)

    // A notebook to outline and scroll to once its card exists (search sets
    // it after changing to the notebook's folder). `focusAt` gives the card's
    // y in this view.
    property string focusPath: ""
    property int focusTries: 0
    signal focusAt(real y)

    onFocusPathChanged: focusTries = 0

    function revealFocus() {
        for (let i = 0; i < notebookCards.count; i++) {
            const card = notebookCards.itemAt(i)
            if (card && card.directory === focusPath) {
                focusPath = ""
                card.highlighted = true
                focusAt(card.mapToItem(root, 0, 0).y)
                return
            }
        }
        // The folder's notebooks are still being listed; give up after 3 s.
        if (++focusTries > 30)
            focusPath = ""
    }

    Timer {
        interval: 100
        repeat: true
        running: root.focusPath !== ""
        onTriggered: root.revealFocus()
    }

    //implicitWidth: content.width
    implicitHeight: content.height

    NotebookDirectoryModel {
        id: entries
        directory: root.directory
        contentDirs: root.contentDirs
    }

    // With Host.documentsAnywhere, the documents directly in this folder.
    FolderListModel {
        id: looseFiles

        folder: Host.documentsAnywhere ? "file://" + root.directory : ""
        showDirs: false
        showFiles: true
        nameFilters: Notebooks.documentNameFilters
        sortField: FolderListModel.Name
    }

    // [{ path, modified }] in natural order.
    readonly property var looseDocuments: {
        const result = []
        for (let i = 0; i < looseFiles.count; i++) {
            result.push({
                path: looseFiles.get(i, "filePath"),
                name: looseFiles.get(i, "fileName"),
                modified: looseFiles.get(i, "fileModified")
            })
        }
        return result.sort((a, b) => Notebooks.naturalCompare(a.name, b.name))
    }
    // PDFs show as a grid of cards, notes as rows.
    readonly property var loosePdfs: looseDocuments.filter(d => !Notebooks.isNote(d.name))
    readonly property var looseNotes: looseDocuments.filter(d => Notebooks.isNote(d.name))

    Column {
        id: content
        width: root.width
        spacing: Style.s(16)

        Text {
            textFormat: Text.PlainText
            color: "#333333"
            text: "Directory Empty"
            font.pointSize: 18
            font.bold: false
            visible: entries.notebooks.values.length == 0 && entries.directories.values.length == 0
                     && root.looseDocuments.length == 0
        }

        Column {
            spacing: Style.s(10)
          //Text {
          //    color: "white"
          //    text: "Directories"
          //    font.pointSize: 18
          //    font.bold: true
          //    visible: entries.directories.values.length > 0
          //}
            // One folder per row, so long names that differ at the end
            // ("Aerodynamics-1", "Aerodynamics-2") fit.
            Column {
                id: directories

                width: root.width
                spacing: Style.s(8)

                Repeater {
                    model: entries.directories

                    delegate: DirectoryPreview {
                        required property var modelData
                        directory: modelData.path
                        name: modelData.name
                        contentDirs: root.contentDirs
                        width: directories.width
                        onClicked: root.changeDir(modelData.path)
                        onMenuRequested: root.edit({ kind: "folder", path: modelData.path })
                    }
                }
            }
        }

        Column {
            spacing: Style.s(10)
          //Text {
          //    color: "white"
          //    text: "Notebooks"
          //    font.pointSize: 18
          //    font.bold: true
          //    visible: entries.notebooks.values.length > 0
          //}
            ColumnLayout {
                id: previews

                width: root.width
                spacing: Style.s(10)

                Repeater {
                    id: notebookCards

                    model: entries.notebooks

                    delegate: NotebookPreview {
                        required property var modelData
                        directory: modelData.path
                        name: modelData.name
                        metadata: modelData.metadata
                        Layout.fillWidth: true
                        onEdit: (target) => root.edit(target)
                    }
                }
            }
        }

        // Documents directly in this folder (Host.documentsAnywhere).
        Flow {
            id: looseFlow

            readonly property int columns: Math.max(1, Math.floor((width + spacing) / (92 + spacing)))

            width: root.width
            spacing: Style.s(8)
            visible: root.loosePdfs.length > 0

            Repeater {
                model: ScriptModel {
                    values: root.loosePdfs
                    objectProp: "path"
                }

                delegate: NotebookVolumeCard {
                    required property var modelData

                    file_path: modelData.path
                    file_modified: modelData.modified

                    // As many as fit, sharing the row's spare width.
                    thumbnailWidth: Math.floor((looseFlow.width - looseFlow.spacing * (looseFlow.columns - 1)) / looseFlow.columns)
                    thumbnailHeight: Math.round(thumbnailWidth * 1.4)

                    onMenuRequested: root.edit({ kind: "volume", path: modelData.path })
                }
            }
        }

        // Notes directly in this folder (Host.documentsAnywhere).
        Column {
            id: noteRows

            width: root.width
            spacing: Style.s(8)
            visible: root.looseNotes.length > 0

            Repeater {
                model: ScriptModel {
                    values: root.looseNotes
                    objectProp: "path"
                }

                delegate: NoteRow {
                    required property var modelData

                    width: noteRows.width
                    path: modelData.path
                    modified: modelData.modified
                }
            }
        }
    }
}
