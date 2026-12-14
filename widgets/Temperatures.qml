pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "utils"
import "sysmon"
import "../services"

// Desktop: CPU and GPU temperatures in the bar as thermometers (empty at
// 30 °C, full at 95 °C; amber from 80 °C and red from 90 °C). The popup has their history, the GPU's load, power, fan and
// memory, and every other sensor (drives, network chip, …).
BarPopupButton {
    id: root

    implicitWidth: barRow.implicitWidth + 24
    implicitHeight: Host.barHeight

    readonly property color cpuColor: "#80bfff"
    readonly property color gpuColor: "#77dd77"

    function levelColor(temp, normal) {
        if (temp >= 90)
            return "#ff5555"
        if (temp >= 80)
            return "#ffaa00"
        return normal
    }

    function degrees(temp) {
        return isNaN(temp) || temp < 0 ? "–" : Math.round(temp) + "°"
    }

    // Graph values: °C on a 0–100 scale, no gaps.
    function graphValues(history) {
        return history.map(v => isNaN(v) ? 0 : v)
    }

    // Fill of a thermometer: empty at 30 °C, full at 95 °C.
    function fraction(temp) {
        return isNaN(temp) || temp < 0 ? 0 : Math.max(0, Math.min(1, (temp - 30) / 65))
    }

    Row {
        id: barRow

        anchors.centerIn: parent
        spacing: 10

        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: Sensors.cpuAvailable
            spacing: 4

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: String.fromCodePoint(0xF0EE0)   // cpu-64-bit
                color: "white"
                font.pixelSize: 18
                font.family: "NotoSans Nerd Font Propo"
            }

            Thermometer {
                anchors.verticalCenter: parent.verticalCenter
                value: root.fraction(Sensors.cpuTemp)
                fillColor: root.levelColor(Sensors.cpuTemp, root.cpuColor)
            }
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            visible: Sensors.gpu !== null
            spacing: 4

            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: String.fromCodePoint(0xF0FB2)   // expansion-card-variant (a graphics card)
                color: "white"
                font.pixelSize: 18
                font.family: "NotoSans Nerd Font Propo"
            }

            Thermometer {
                anchors.verticalCenter: parent.verticalCenter
                value: root.fraction(Sensors.gpuTemp)
                fillColor: root.levelColor(Sensors.gpuTemp, root.gpuColor)
            }
        }

        // Nothing to show at all.
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: !Sensors.cpuAvailable && Sensors.gpu === null
            text: String.fromCodePoint(0xF050F)   // thermometer
            color: "gray"
            font.pixelSize: 16
            font.family: "NotoSans Nerd Font Propo"
        }
    }

    popup: Rectangle {
        implicitWidth: 460
        implicitHeight: content.implicitHeight + 32
        color: "transparent"

        ColumnLayout {
            id: content

            x: 16
            y: 16
            width: parent.width - 32
            spacing: 8

            GraphCard {
                Layout.fillWidth: true
                visible: Sensors.cpuAvailable

                title: "CPU"
                value: root.degrees(Sensors.cpuTemp) + "C"
                valueColor: root.levelColor(Sensors.cpuTemp, "white")
                details: Sensors.cpuDetails.map(d => ({ color: "#555555", text: d.label + " " + root.degrees(d.temp) }))
                capacity: Sensors.historyLength
                series: [{ values: root.graphValues(Sensors.cpuHistory), color: root.cpuColor }]
            }

            // Without a CPU sensor driver there's nothing to read.
            Rectangle {
                Layout.fillWidth: true
                visible: !Sensors.cpuAvailable
                implicitHeight: hint.implicitHeight + 24
                radius: 12
                color: "#1c1c1c"

                Text {
                    id: hint

                    x: 12
                    y: 12
                    width: parent.width - 24
                    text: "No CPU temperature sensor. On AMD, load the k10temp driver:\n"
                          + "sudo modprobe k10temp\n"
                          + "and to load it at boot:\n"
                          + "echo k10temp | sudo tee /etc/modules-load.d/k10temp.conf"
                    color: "#aaaaaa"
                    font.pixelSize: 12
                    wrapMode: Text.Wrap
                }
            }

            GraphCard {
                Layout.fillWidth: true
                visible: Sensors.gpu !== null

                title: Sensors.gpu ? Sensors.gpu.name.replace(/^NVIDIA (GeForce )?/, "") : "GPU"
                value: root.degrees(Sensors.gpuTemp) + "C"
                valueColor: root.levelColor(Sensors.gpuTemp, "white")
                details: {
                    const g = Sensors.gpu
                    if (!g)
                        return []
                    const result = []
                    if (g.utilization >= 0)
                        result.push({ color: "#555555", text: Math.round(g.utilization) + "% load" })
                    if (g.power >= 0)
                        result.push({ color: "#555555", text: Math.round(g.power) + (g.powerLimit > 0 ? "/" + Math.round(g.powerLimit) : "") + " W" })
                    if (g.fan >= 0)
                        result.push({ color: "#555555", text: "fan " + Math.round(g.fan) + "%" })
                    return result
                }
                capacity: Sensors.historyLength
                series: [{ values: root.graphValues(Sensors.gpuHistory), color: root.gpuColor }]
            }

            // GPU memory, like the filesystem rows in the system monitor.
            Rectangle {
                Layout.fillWidth: true
                visible: Sensors.gpu !== null && Sensors.gpu.memoryTotal > 0
                implicitHeight: 44
                radius: 12
                color: "#1c1c1c"

                readonly property real fraction: Sensors.gpu && Sensors.gpu.memoryTotal > 0
                                                 ? Sensors.gpu.memoryUsed / Sensors.gpu.memoryTotal : 0

                Text {
                    x: 12
                    y: 6
                    text: "GPU memory"
                    color: "#aaaaaa"
                    font.pixelSize: 12
                }

                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 6
                    text: Sensors.gpu ? SystemStats.formatBytes(Sensors.gpu.memoryUsed * 1048576)
                                        + " / " + SystemStats.formatBytes(Sensors.gpu.memoryTotal * 1048576) : ""
                    color: "white"
                    font.pixelSize: 12
                    font.features: { "tnum": 1 }
                }

                Rectangle {
                    x: 12
                    y: 28
                    width: parent.width - 24
                    height: 6
                    radius: 3
                    color: "#333333"

                    Rectangle {
                        width: parent.width * parent.parent.fraction
                        height: parent.height
                        radius: 3
                        color: root.gpuColor
                    }
                }
            }

            Text {
                Layout.fillWidth: true
                Layout.topMargin: 8
                visible: Sensors.drives.length + Sensors.others.length > 0
                text: "Other sensors"
                color: "#aaaaaa"
                font.pixelSize: 12
                font.bold: true
            }

            // A ScriptModel, so rows are updated in place on each reading
            // rather than rebuilt.
            Repeater {
                model: ScriptModel {
                    objectProp: "name"
                    values: [...Sensors.drives.map(d => ({ name: d.name, temp: d.temp, high: d.high, icon: 0xF02CA })),
                             ...Sensors.others.map(o => ({ name: o.name + (o.label.startsWith("temp") ? "" : " · " + o.label),
                                                           temp: o.temp, high: o.high, icon: 0xF050F }))]
                }

                delegate: RowLayout {
                    id: sensorRow

                    required property var modelData

                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    Layout.rightMargin: 4
                    spacing: 10

                    Text {
                        Layout.preferredWidth: 20
                        text: String.fromCodePoint(sensorRow.modelData.icon)
                        color: "#aaaaaa"
                        font.pixelSize: 15
                    }

                    Text {
                        Layout.fillWidth: true
                        text: sensorRow.modelData.name
                        color: "white"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }

                    Text {
                        text: root.degrees(sensorRow.modelData.temp) + "C"
                              + (sensorRow.modelData.high > 0 ? "  / " + root.degrees(sensorRow.modelData.high) : "")
                        color: sensorRow.modelData.high > 0 && sensorRow.modelData.temp >= sensorRow.modelData.high - 5
                               ? "#ffaa00" : "white"
                        font.pixelSize: 13
                        font.features: { "tnum": 1 }
                    }
                }
            }
        }
    }
}
