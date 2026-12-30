import QtQuick
import QtQuick.Layouts
import "../utils"
import "../../services"

// Creates a folder (target { kind: "newFolder", parent }) or edits one
// (target { kind: "folder", path }): rename it, plus the Manage actions.
// While a volume inside it is open in Xournal++, it can't be renamed, moved
// or trashed.
Sheet {
    id: editor

    required property var target
    required property string basePath

    readonly property bool creating: target.kind === "newFolder"
    readonly property string folderName: creating ? "" : target.path.substring(target.path.lastIndexOf("/") + 1)
    readonly property string parentPath: creating ? target.parent : target.path.substring(0, target.path.lastIndexOf("/"))
    readonly property bool hasOpenVolumes: !creating && Notebooks.hasOpenInside(target.path)

    property bool busy: false

    title: creating ? "New folder" : "Edit folder"

    function save() {
        const name = nameField.text.trim()
        if (!creating && name === folderName) {
            closed()
            return
        }
        const problem = Notebooks.nameError(name)
                        || (hasOpenVolumes ? "Close the volumes open in Xournal++ before renaming the folder." : "")
        if (problem) {
            error = problem
            return
        }
        error = ""
        busy = true
        if (creating)
            Notebooks.createFolder(parentPath + "/" + name, finish)
        else
            Notebooks.move(target.path, parentPath + "/" + name, finish)
    }

    function finish(problem) {
        // Closed while it was working.
        if (!editor)
            return
        busy = false
        if (problem)
            error = problem
        else
            closed()
    }

    Component.onCompleted: {
        if (creating)
            nameField.forceActiveFocus()
    }

    SectionLabel {
        text: "Name"
    }

    InputField {
        id: nameField

        Layout.fillWidth: true
        enabled: !editor.hasOpenVolumes
        text: editor.folderName
        placeholderText: "e.g. Semester 1"
        onAccepted: editor.save()
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: editor.hasOpenVolumes
        text: "Volumes inside it are open in Xournal++; close them to rename the folder."
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: editor.creating
        text: "Folders group notebooks and other folders."
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Style.s(10)
        spacing: Style.s(8)

        ActionButton {
            Layout.fillWidth: true
            text: editor.creating ? "Create" : "Save"
            primary: true
            enabled: !editor.busy && !manage.busy
            onClicked: editor.save()
        }

        ActionButton {
            Layout.fillWidth: true
            text: "Cancel"
            onClicked: editor.closed()
        }
    }

    ManageSection {
        id: manage

        Layout.fillWidth: true
        visible: !editor.creating

        path: editor.creating ? "" : editor.target.path
        basePath: editor.basePath
        trashWarning: "Everything inside it, notebooks included, goes to the trash too. "
                      + "You can restore it from there."
        blockedReason: editor.hasOpenVolumes
                       ? "Volumes inside it are open in Xournal++. Close them to move the folder or put it in the trash."
                       : ""

        onFailed: (message) => editor.error = message
        onFinished: editor.closed()
    }
}
