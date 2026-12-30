import QtQuick
import QtQuick.Layouts
import "../utils"
import "../../services"

// Starts a volume (target { kind: "newVolume", notebookPath, notebookName,
// template, nextNumber }): its number and title, and the template to copy.
// Creating opens it in Xournal++. Leaving the title empty makes it
// "Untitled", so naming it is never required.
Sheet {
    id: editor

    required property var target
    required property string basePath

    property string template: target.template.replace(/\.xopp$/i, "")
    property bool busy: false

    readonly property string fileName: Notebooks.volumeFileName(numberField.text,
                                                                 titleField.text.trim() || "Untitled",
                                                                 ".xopp")

    title: "New volume"

    function create() {
        const problem = !/^(\d{2,3})?$/.test(numberField.text) ? "The number must have two or three digits, or be empty."
                      : Notebooks.nameError(fileName)
        if (problem) {
            error = problem
            return
        }
        error = ""
        busy = true
        Notebooks.createNewVolume(target.notebookPath, fileName, template, (problem) => {
            // Closed while it was working.
            if (!editor)
                return
            editor.busy = false
            if (problem)
                editor.error = problem
            else
                editor.closed()
        })
    }

    Component.onCompleted: titleField.forceActiveFocus()

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        text: "In " + editor.target.notebookName
        color: "#aaaaaa"
        font.pixelSize: 13
        elide: Text.ElideRight
    }

    SectionLabel {
        text: "Name"
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(8)

        InputField {
            id: numberField

            Layout.preferredWidth: Style.w(64)
            text: Notebooks.formatVolumeNumber(editor.target.nextNumber)
            placeholderText: "##"
            horizontalAlignment: TextInput.AlignHCenter
            inputMethodHints: Qt.ImhDigitsOnly
            validator: RegularExpressionValidator { regularExpression: /\d{0,3}/ }
            onAccepted: editor.create()
        }

        InputField {
            id: titleField

            Layout.fillWidth: true
            placeholderText: "Untitled"
            onAccepted: editor.create()
        }
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        text: "Saved as " + editor.fileName
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.WrapAnywhere
    }

    SectionLabel {
        text: "Template"
    }

    TemplatePicker {
        Layout.fillWidth: true
        notebookPath: editor.target.notebookPath
        selected: editor.template
        onPicked: (name) => editor.template = name
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Style.s(10)
        spacing: Style.s(8)

        ActionButton {
            Layout.fillWidth: true
            text: "Create and open"
            primary: true
            enabled: !editor.busy
            onClicked: editor.create()
        }

        ActionButton {
            Layout.fillWidth: true
            text: "Cancel"
            onClicked: editor.closed()
        }
    }
}
