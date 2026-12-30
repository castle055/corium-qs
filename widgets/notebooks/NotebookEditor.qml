import QtQuick
import QtQuick.Layouts
import "../utils"
import "../../services"

// Creates a notebook (target { kind: "newNotebook", parent }) or edits one
// (target { kind: "notebook", path, metadata }): its name, folder name,
// colour and template, plus the Manage actions. While one of its volumes is
// open in Xournal++, its folder can't be renamed, moved or trashed.
Sheet {
    id: editor

    required property var target
    required property string basePath

    readonly property bool creating: target.kind === "newNotebook"
    readonly property var metadata: creating ? {} : (target.metadata ?? {})
    readonly property string folderName: creating ? "" : target.path.substring(target.path.lastIndexOf("/") + 1)
    readonly property string parentPath: creating ? target.parent : target.path.substring(0, target.path.lastIndexOf("/"))
    readonly property bool hasOpenVolumes: !creating && Notebooks.hasOpenInside(target.path)

    readonly property string defaultColor: "#001115"
    // Dark enough for the white text on the cards. The first is the default.
    readonly property var swatches: ["#001115", "#002233", "#003344", "#002222", "#002200", "#1f2a00",
                                     "#2b2200", "#331a00", "#440000", "#33001f", "#22003a", "#222222"]

    property string color: metadata.color || defaultColor
    property string template: (metadata.template || "default").replace(/\.xopp$/i, "")
    property bool busy: false

    title: creating ? "New notebook" : "Edit notebook"

    function validColor(text) {
        return /^#[0-9a-fA-F]{6}$/.test(text)
    }

    function save() {
        const name = nameField.text.trim()
        const folder = creating ? name : folderField.text.trim()

        const nameProblem = Notebooks.nameError(folder)
                            || (!creating && folder !== folderName && hasOpenVolumes
                                ? "Close its volumes in Xournal++ before renaming the folder." : "")
        if (nameProblem) {
            error = nameProblem
            return
        }

        // Keep fields this editor doesn't know about.
        const meta = Object.assign({}, metadata)
        if (!creating && name.length > 0)
            meta.name = name
        else
            delete meta.name
        meta.color = color
        if (template === "default")
            delete meta.template
        else
            meta.template = template

        error = ""
        busy = true

        if (creating) {
            Notebooks.createNotebook(parentPath + "/" + folder, meta, finish)
            return
        }

        Notebooks.writeMetadata(target.path, meta, (problem) => {
            if (problem || folder === folderName)
                finish(problem)
            else
                Notebooks.move(target.path, parentPath + "/" + folder, finish)
        })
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

    // What the card will look like.
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: Style.s(56)
        radius: Style.s(8)
        color: editor.color

        Text {
            textFormat: Text.PlainText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.leftMargin: Style.s(18)
            anchors.rightMargin: Style.s(18)
            anchors.verticalCenter: parent.verticalCenter

            text: String.fromCodePoint(0xF02D) + "  "
                  + (nameField.text.trim() || (editor.creating ? "New notebook" : folderField.text.trim()))
            color: "white"
            font.pointSize: 14
            font.family: "NotoSans Nerd Font Propo"
            elide: Text.ElideRight
        }
    }

    SectionLabel {
        text: "Name"
    }

    InputField {
        id: nameField

        Layout.fillWidth: true
        text: editor.metadata.name ?? ""
        placeholderText: editor.creating ? "e.g. Fluid Mechanics" : editor.folderName
        onAccepted: editor.save()
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: !editor.creating
        text: "Leave it empty to show the folder name."
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    SectionLabel {
        visible: !editor.creating
        text: "Folder name"
    }

    InputField {
        id: folderField

        Layout.fillWidth: true
        visible: !editor.creating
        enabled: !editor.hasOpenVolumes
        text: editor.folderName
        onAccepted: editor.save()
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: editor.hasOpenVolumes
        text: "Some of its volumes are open in Xournal++; close them to rename the folder."
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    SectionLabel {
        text: "Colour"
    }

    Flow {
        Layout.fillWidth: true
        spacing: Style.s(8)

        Repeater {
            model: editor.swatches

            delegate: Rectangle {
                id: swatch

                required property string modelData
                readonly property bool selected: editor.color.toLowerCase() === modelData

                // Two rows of six.
                width: (parent.width - 5 * 8) / 6
                height: Style.s(44)
                radius: Style.radius
                color: modelData
                border.width: selected ? 2 : 1
                border.color: selected ? "#80bfff" : "#404040"

                Text {
                    textFormat: Text.PlainText
                    anchors.centerIn: parent
                    visible: swatch.selected
                    text: String.fromCodePoint(0xF00C)
                    color: "white"
                    font.pixelSize: Style.f(16)
                    font.family: "NotoSans Nerd Font Propo"
                }

                ClickArea {
                    anchors.fill: parent
                    onClicked: {
                        editor.color = swatch.modelData
                        colorField.text = swatch.modelData
                    }
                }
            }
        }
    }

    InputField {
        id: colorField

        Layout.fillWidth: true
        text: editor.color
        placeholderText: "#RRGGBB"
        onTextEdited: {
            if (editor.validColor(text.trim()))
                editor.color = text.trim()
        }
    }

    SectionLabel {
        text: "Template for new volumes"
    }

    TemplatePicker {
        Layout.fillWidth: true
        notebookPath: editor.creating ? "" : editor.target.path
        selected: editor.template
        onPicked: (name) => editor.template = name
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
        trashWarning: "All its volumes go to the trash too. You can restore them from there."
        blockedReason: editor.hasOpenVolumes
                       ? "Some of its volumes are open in Xournal++. Close them to move the notebook or put it in the trash."
                       : ""

        onFailed: (message) => editor.error = message
        onFinished: editor.closed()
    }
}
