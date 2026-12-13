import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel

Item {
    id: root

    required property string directory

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
    }

    Column {
        id: content
        width: root.width
        spacing: 16

        Text {
            color: "#333333"
            text: "Directory Empty"
            font.pointSize: 18
            font.bold: false
            visible: entries.notebooks.values.length == 0 && entries.directories.values.length == 0
        }

        Column {
            spacing: 10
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
                spacing: 8

                Repeater {
                    model: entries.directories

                    delegate: DirectoryPreview {
                        required property var modelData
                        directory: modelData.path
                        name: modelData.name
                        width: directories.width
                        onClicked: root.changeDir(modelData.path)
                        onMenuRequested: root.edit({ kind: "folder", path: modelData.path })
                    }
                }
            }
        }

        Column {
            spacing: 10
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
                spacing: 10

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
    }
}
