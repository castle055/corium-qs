import QtQuick
import QtQuick.Layouts
import "../utils"
import "../../services"

// The actions every editor offers for what it edits: show it in the file
// manager, move it, or move it to the trash (after a second tap). Moves go to
// a folder, or to another notebook when `moveToNotebooks` is set (volumes).
// While `blockedReason` is set (something is open in Xournal++), moving and
// trashing are off and the reason is shown instead.
ColumnLayout {
    id: manage

    required property string path
    required property string basePath
    property bool moveToNotebooks: false
    // Shown under the trash button once it asks for confirmation.
    property string trashWarning: "You can restore it from the trash."
    property string blockedReason: ""

    property bool busy: false
    property bool moving: false
    property bool confirmTrash: false
    property var destinations: []

    signal failed(string message)
    signal finished()

    readonly property string parentPath: path.substring(0, path.lastIndexOf("/"))
    readonly property string fileName: path.substring(path.lastIndexOf("/") + 1)

    onBlockedReasonChanged: {
        if (blockedReason) {
            moving = false
            confirmTrash = false
        }
    }

    spacing: Style.s(10)

    function startMove() {
        confirmTrash = false
        moving = !moving
        if (!moving)
            return
        Notebooks.listDirectories(basePath, (found) => {
            if (!manage)
                return
            // Not where it already is, and a folder can't go inside itself.
            manage.destinations = (manage.moveToNotebooks ? found.notebooks : found.folders)
                .filter(dir => dir !== manage.parentPath && dir !== manage.path
                        && !dir.startsWith(manage.path + "/"))
        })
    }

    function moveTo(dir) {
        busy = true
        Notebooks.move(path, dir + "/" + fileName, (error) => {
            if (!manage)
                return
            busy = false
            if (error)
                manage.failed(error)
            else
                manage.finished()
        })
    }

    function trash() {
        moving = false
        if (!confirmTrash) {
            confirmTrash = true
            return
        }
        busy = true
        Notebooks.trash(path, (error) => {
            if (!manage)
                return
            busy = false
            if (error)
                manage.failed(error)
            else
                manage.finished()
        })
    }

    SectionLabel {
        text: "Manage"
    }

    // Equal thirds with short labels, so nothing moves when a label changes.
    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(8)

        ActionButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: "Show in files"
            onClicked: Notebooks.showInFileManager(manage.moveToNotebooks ? manage.parentPath : manage.path)
        }

        ActionButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: manage.moving ? "Cancel move" : "Move to…"
            enabled: !manage.busy && !manage.blockedReason
            onClicked: manage.startMove()
        }

        ActionButton {
            Layout.fillWidth: true
            Layout.preferredWidth: 1
            text: manage.confirmTrash ? "Confirm" : "Trash"
            danger: true
            enabled: !manage.busy && !manage.blockedReason
            onClicked: manage.trash()
        }
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: manage.blockedReason.length > 0

        text: manage.blockedReason
        color: "#aaaaaa"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: manage.confirmTrash

        text: "Tap Confirm to move it to the trash. " + manage.trashWarning
        color: "#ffaa00"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    SectionLabel {
        visible: manage.moving
        text: manage.moveToNotebooks ? "Move into notebook" : "Move into folder"
    }

    DestinationList {
        Layout.fillWidth: true
        visible: manage.moving
        enabled: !manage.busy

        basePath: manage.basePath
        destinations: manage.destinations
        notebooks: manage.moveToNotebooks

        onPicked: (dir) => manage.moveTo(dir)
    }
}
