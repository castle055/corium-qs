import QtQuick
import QtQuick.Layouts
import "../utils"
import "../../services"

// Edits one volume (target { kind: "volume", path }): rename it, open,
// duplicate, plus the Manage actions. While it's open in Xournal++, renaming,
// moving and trashing are off, because Xournal++ would keep saving to the old
// path. For PDFs, the title stored inside the file is offered as a title.
Sheet {
    id: editor

    required property var target
    required property string basePath

    readonly property string fileName: target.path.substring(target.path.lastIndexOf("/") + 1)
    readonly property string directory: target.path.substring(0, target.path.lastIndexOf("/"))
    readonly property var parts: Notebooks.parseVolumeName(fileName)
    readonly property bool isPdf: parts.extension.toLowerCase() === ".pdf"
    readonly property bool isOpen: Notebooks.openFiles[target.path] !== undefined

    // Only rename when a field was actually changed, so saving an untouched
    // name doesn't turn spaces in the file name into underscores.
    readonly property bool renamed: numberField.text !== parts.number || titleField.text.trim() !== parts.title
    readonly property string newFileName: renamed
                                          ? Notebooks.volumeFileName(numberField.text, titleField.text, parts.extension)
                                          : fileName

    // undefined while it's being read, -1 if it couldn't be.
    property var pageCount: undefined
    // { size, modified }, once read.
    property var info: null
    property int nextNumber: 0
    // The title stored inside a PDF, usable as a file name.
    property string pdfTitle: ""
    property bool busy: false

    title: "Edit volume"

    function save() {
        if (!renamed) {
            closed()
            return
        }
        const problem = isOpen ? "Close it in Xournal++ first: it would keep saving under the old name."
                      : titleField.text.trim().length === 0 ? "The title can't be empty."
                      : !/^(\d{2,3})?$/.test(numberField.text) ? "The number must have two or three digits, or be empty."
                      : Notebooks.nameError(newFileName)
        if (problem) {
            error = problem
            return
        }
        error = ""
        busy = true
        Notebooks.move(target.path, directory + "/" + newFileName, finish)
    }

    function duplicate() {
        // As the next volume, so it lands at the end of the strip.
        const number = parts.number ? Notebooks.formatVolumeNumber(nextNumber) : ""
        const copyName = Notebooks.volumeFileName(number, parts.title + " copy", parts.extension)
        error = ""
        busy = true
        Notebooks.copy(target.path, directory + "/" + copyName, finish)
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
        // Long names start at the beginning, not the end.
        titleField.cursorPosition = 0

        // Each checks the editor is still open when the answer comes.
        Notebooks.getPageCount(target.path, (count) => {
            if (editor)
                editor.pageCount = count
        })
        Notebooks.fileInfo(target.path, (info) => {
            if (editor)
                editor.info = info
        })
        Notebooks.listVolumes(directory, (names) => {
            if (editor)
                editor.nextNumber = Notebooks.nextVolumeNumber(names)
        })
        if (isPdf) {
            Notebooks.pdfTitle(target.path, (title) => {
                if (editor)
                    editor.pdfTitle = title.replace(/\//g, "-").replace(/\s+/g, " ").trim()
            })
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Style.s(16)

        XoppThumbnail {
            id: preview

            Layout.preferredWidth: Style.w(120)
            Layout.preferredHeight: Style.s(168)
            Layout.alignment: Qt.AlignTop
            xoppPath: editor.target.path
            mTime: editor.info ? editor.info.modified : new Date(NaN)
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignTop
            spacing: Style.s(6)

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: editor.fileName
                color: "white"
                font.pixelSize: 14
                font.bold: true
                wrapMode: Text.WrapAnywhere
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                visible: editor.isOpen
                text: "Open in Xournal++"
                color: "#80bfff"
                font.pixelSize: 12
            }

            Repeater {
                model: [
                    (editor.isPdf ? "PDF" : "Xournal++") + " · "
                        + (editor.pageCount === undefined ? "…"
                           : editor.pageCount < 0 ? "pages unknown"
                           : editor.pageCount + (editor.pageCount === 1 ? " page" : " pages")),
                    editor.info ? SystemStats.formatBytes(editor.info.size) : "…",
                    editor.info ? "Modified " + Qt.formatDateTime(editor.info.modified, "d MMM yyyy, HH:mm") : "…"
                ]

                delegate: Text {
                    required property string modelData

                    Layout.fillWidth: true
                    text: modelData
                    color: "#aaaaaa"
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }

            Item {
                Layout.fillHeight: true
            }

            ActionButton {
                Layout.fillWidth: true
                text: editor.isOpen ? "Switch to it" : "Open"
                primary: true
                onClicked: {
                    Notebooks.open(editor.target.path)
                    editor.closed()
                }
            }

            ActionButton {
                Layout.fillWidth: true
                text: "Duplicate"
                enabled: !editor.busy && !manage.busy
                onClicked: editor.duplicate()
            }
        }
    }

    // Why the thumbnail or the page count is missing.
    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: text.length > 0
        text: [
            preview.error ? "No preview: " + preview.error : "",
            editor.pageCount !== undefined && editor.pageCount < 0
                ? "The page count can't be read; the file may be damaged or still being written." : ""
        ].filter(line => line.length > 0).join("\n")
        color: "#ffaa00"
        font.pixelSize: 12
        wrapMode: Text.Wrap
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
            enabled: !editor.isOpen
            text: editor.parts.number
            placeholderText: "##"
            horizontalAlignment: TextInput.AlignHCenter
            inputMethodHints: Qt.ImhDigitsOnly
            validator: RegularExpressionValidator { regularExpression: /\d{0,3}/ }
            onAccepted: editor.save()
        }

        InputField {
            id: titleField

            Layout.fillWidth: true
            enabled: !editor.isOpen
            text: editor.parts.title
            placeholderText: "Title"
            onAccepted: editor.save()
        }
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        text: editor.isOpen ? "Close it in Xournal++ to rename it."
              : editor.renamed ? "Saved as " + editor.newFileName
              : "The number sets the order in the strip."
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.WrapAnywhere
    }

    // A PDF's own title, usually better than a downloaded file's name.
    ColumnLayout {
        Layout.fillWidth: true
        visible: editor.pdfTitle.length > 0 && editor.pdfTitle !== titleField.text.trim() && !editor.isOpen
        spacing: Style.s(8)

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            text: "Title inside the PDF: “" + editor.pdfTitle + "”"
            color: "#aaaaaa"
            font.pixelSize: 12
            wrapMode: Text.Wrap
        }

        ActionButton {
            text: "Use this title"
            onClicked: titleField.text = editor.pdfTitle
        }
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.topMargin: Style.s(10)
        spacing: Style.s(8)

        ActionButton {
            Layout.fillWidth: true
            text: "Save"
            primary: true
            enabled: editor.renamed && !editor.isOpen && !editor.busy && !manage.busy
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

        path: editor.target.path
        basePath: editor.basePath
        moveToNotebooks: true
        blockedReason: editor.isOpen ? "It's open in Xournal++. Close it there to move it or put it in the trash." : ""

        onFailed: (message) => editor.error = message
        onFinished: editor.closed()
    }
}
