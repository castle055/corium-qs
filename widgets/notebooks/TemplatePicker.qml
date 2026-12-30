import Quickshell
import QtQuick
import QtQuick.Layouts
import "../utils"
import "../../services"

// Chips for choosing a template: "Default", plus every template in the
// notebook's .templates folder (when `notebookPath` is set) and in the global
// templates folder. A `selected` template that no longer exists is still
// listed, marked missing, so it's clear why the default would be used.
ColumnLayout {
    id: picker

    property string notebookPath: ""
    property string selected: "default"
    property var templates: []

    signal picked(string name)

    spacing: Style.s(10)

    Component.onCompleted: {
        Notebooks.listTemplates(notebookPath ? [notebookPath + "/.templates", Notebooks.templateDir]
                                             : [Notebooks.templateDir],
                                (names) => {
            if (picker)
                picker.templates = names.filter(name => name !== "default")
        })
    }

    Flow {
        Layout.fillWidth: true
        spacing: Style.s(8)

        Repeater {
            model: {
                const names = ["default", ...picker.templates]
                if (!names.includes(picker.selected))
                    names.push(picker.selected)
                return names
            }

            delegate: Chip {
                required property string modelData

                text: modelData === "default" ? "Default"
                      : picker.templates.includes(modelData) ? modelData
                      : modelData + " (missing)"
                selected: picker.selected === modelData
                onClicked: picker.picked(modelData)
            }
        }
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        text: "Templates are .xopp files in " + (picker.notebookPath ? "this notebook's .templates folder or in " : "")
              + Notebooks.templateDir.replace(Quickshell.env("HOME"), "~")
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }
}
