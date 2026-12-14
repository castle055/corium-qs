import QtQuick
import "../../services"

// A titled card with a big current value, coloured legend entries and a
// history graph (values 0–100). Used by the system monitor, network and
// temperature popups.
Rectangle {
    id: card

    property string title
    property string value
    property color valueColor: "white"
    // [{ color, text }]
    property var details: []
    property alias series: graph.series
    // How many samples the graph's x axis spans.
    property alias capacity: graph.capacity

    height: column.implicitHeight + 20
    radius: 12
    color: "#1c1c1c"

    Column {
        id: column

        x: 12
        y: 10
        width: parent.width - 24
        spacing: 6

        Item {
            width: parent.width
            height: valueText.height

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: 12

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: card.title
                    color: "#aaaaaa"
                    font.pixelSize: 13
                }

                Repeater {
                    model: card.details

                    delegate: Row {
                        required property var modelData

                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 6

                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8
                            radius: 4
                            color: parent.modelData.color
                        }

                        Text {
                            text: parent.modelData.text
                            color: "#aaaaaa"
                            font.pixelSize: 11
                            font.features: { "tnum": 1 }
                        }
                    }
                }
            }

            Text {
                id: valueText

                anchors.right: parent.right
                text: card.value
                color: card.valueColor
                font.pixelSize: 18
                font.bold: true
                font.features: { "tnum": 1 }
            }
        }

        Graph {
            id: graph

            width: parent.width
            height: 64
            capacity: SystemStats.historyLength
        }
    }
}
