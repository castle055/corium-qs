import Quickshell
import QtQuick
import QtQuick.Layouts
import "../../services"

// The volumes opened most recently, from any notebook, each labelled with its
// notebook (Notebooks.recentVolumes). Shown at the top of the root folder.
ColumnLayout {
    id: root

    property int thumbnailWidth: 92
    property int thumbnailHeight: 129

    // Open a volume's editor: { kind: "volume", path }.
    signal edit(var target)

    spacing: Style.s(10)

    SectionLabel {
        Layout.topMargin: 0
        text: "Recent"
    }

    Item {
        Layout.fillWidth: true
        implicitHeight: strip.height

        FontMetrics {
            id: captionMetrics
            font.pointSize: 9
        }

        ListView {
            id: strip

            width: parent.width
            height: root.thumbnailHeight + 6 + captionMetrics.height * 2

            orientation: ListView.Horizontal
            spacing: Style.s(8)
            boundsBehavior: Flickable.StopAtBounds

            model: ScriptModel {
                values: Notebooks.recentVolumes
                objectProp: "path"
            }

            delegate: NotebookVolumeCard {
                required property var modelData

                file_path: modelData.path
                file_modified: modelData.modified
                showNotebook: true

                thumbnailWidth: root.thumbnailWidth
                thumbnailHeight: root.thumbnailHeight

                onMenuRequested: root.edit({ kind: "volume", path: modelData.path })
            }
        }

        EdgeFade {
            anchors.left: strip.left
            height: strip.height
            visible: !strip.atXBeginning
        }

        EdgeFade {
            anchors.right: strip.right
            height: strip.height
            visible: !strip.atXEnd
            rightEdge: true
        }
    }
}
