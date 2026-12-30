pragma ComponentBehavior: Bound

import QtQuick
import "utils"
import "sysmon"
import "../services"

// CPU, memory and swap as three small bars, filled from the bottom. They keep
// their colour while things are fine and turn amber, then red, when the
// system is running short. Opens graphs, disk space, processes and services.
BarPopupButton {
    id: root

    property var screen

    implicitWidth: content.implicitWidth + 2 * Host.buttonPadding
    implicitHeight: Host.barHeight

    fullHeight: true
    // The pages have filter fields.
    keyboardFocus: true

    readonly property color cpuColor: "#80bfff"
    readonly property color memoryColor: "#77dd77"
    readonly property color swapColor: "#c58aff"
    readonly property color gpuMemoryColor: "#5fd7d7"

    // "processes" or "services"
    property string page: "processes"

    function levelColor(percent, normal) {
        if (percent >= 95)
            return "#ff5555"
        if (percent >= 80)
            return "#ffaa00"
        return normal
    }

    // Like the other widgets: an icon followed by its value, here three small
    // bars (CPU, then memory and swap) drawn as one compact chart.
    Row {
        id: content

        anchors.centerIn: parent
        spacing: 4

        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter

            text: String.fromCodePoint(0xF035B)
            color: "white"
            font.pixelSize: 18
        }

        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Meter {
                value: SystemStats.cpu
                fillColor: root.levelColor(SystemStats.cpu, root.cpuColor)
            }

            Meter {
                value: SystemStats.memory
                fillColor: root.levelColor(SystemStats.memory, root.memoryColor)
            }

            Meter {
                value: SystemStats.swap
                fillColor: root.levelColor(SystemStats.swap, root.swapColor)
            }
        }
    }

    popup: Item {
        implicitWidth: Style.w(560)
        implicitHeight: root.screen ? root.screen.height - Host.barHeight : 800

        Item {
            anchors.fill: parent
            anchors.margins: Style.s(16)

            // Disk space: one thin bar per filesystem, no history.

            Column {
                id: disks

                width: parent.width
                spacing: 4

                Repeater {
                    model: SystemStats.filesystems

                    delegate: FilesystemRow {
                        fillColor: root.levelColor(percent, "#777777")
                    }
                }
            }

            // Graphs, stacked so their time axes line up.

            Column {
                id: graphs

                anchors.top: disks.bottom
                anchors.topMargin: Style.s(12)
                width: parent.width
                spacing: Style.s(8)

                GraphCard {
                    width: parent.width
                    title: "CPU"
                    value: Math.round(SystemStats.cpu) + "%"
                    valueColor: root.levelColor(SystemStats.cpu, "white")
                    details: [{ color: root.cpuColor, text: SystemStats.cores + " cores" }]
                    series: [{ values: SystemStats.cpuHistory, color: root.cpuColor }]
                }

                GraphCard {
                    width: parent.width
                    title: "Memory"
                    value: Math.round(SystemStats.memory) + "%"
                    valueColor: root.levelColor(SystemStats.memory, "white")
                    details: [
                        { color: root.memoryColor,
                          text: SystemStats.formatBytes(SystemStats.memoryUsed) + " / "
                                + SystemStats.formatBytes(SystemStats.memoryTotal) },
                        { color: root.swapColor,
                          text: SystemStats.swapTotal > 0
                                ? "Swap " + SystemStats.formatBytes(SystemStats.swapUsed) + " / "
                                  + SystemStats.formatBytes(SystemStats.swapTotal)
                                : "No swap" },
                    ]
                    series: [
                        { values: SystemStats.swapHistory, color: root.swapColor },
                        { values: SystemStats.memoryHistory, color: root.memoryColor },
                    ]
                }

                // GPU memory (NVIDIA, from the Sensors service). Desktop only:
                // the tablet never creates Sensors, which polls hwmon and
                // nvidia-smi.
                Loader {
                    width: parent.width
                    active: Host.desktop && Sensors.gpu !== null && Sensors.gpu.memoryTotal > 0
                    visible: active

                    sourceComponent: GraphCard {
                        // Guarded: Sensors.gpu goes null for a moment before the card is unloaded.
                        readonly property var gpu: Sensors.gpu ?? { memoryUsed: 0, memoryTotal: 1 }
                        readonly property real percent: 100 * gpu.memoryUsed / gpu.memoryTotal

                        title: "GPU memory"
                        value: Math.round(percent) + "%"
                        valueColor: root.levelColor(percent, "white")
                        details: [{ color: root.gpuMemoryColor,
                                    text: SystemStats.formatBytes(gpu.memoryUsed * 1048576) + " / "
                                          + SystemStats.formatBytes(gpu.memoryTotal * 1048576) }]
                        capacity: Sensors.historyLength
                        series: [{ values: Sensors.gpuMemoryHistory, color: root.gpuMemoryColor }]
                    }
                }
            }

            Text {
                id: graphCaption
                textFormat: Text.PlainText

                anchors.top: graphs.bottom
                anchors.topMargin: 4
                anchors.right: parent.right
                text: "Last " + Math.round(SystemStats.historyLength * SystemStats.interval / 60000) + " minutes"
                color: "#666666"
                font.pixelSize: 11
            }

            // Processes / Services switch

            TabSwitcher {
                id: tabs

                anchors.top: graphCaption.bottom
                anchors.topMargin: Style.s(10)
                width: parent.width

                model: [
                    { value: "processes", label: "Processes" },
                    { value: "services", label: "Services" },
                ]
                current: root.page
                onActivated: value => root.page = value
            }

            ProcessesPage {
                anchors.top: tabs.bottom
                anchors.topMargin: Style.s(12)
                anchors.bottom: parent.bottom
                width: parent.width

                visible: root.page === "processes"
                active: root.popupVisible && visible
            }

            ServicesPage {
                anchors.top: tabs.bottom
                anchors.topMargin: Style.s(12)
                anchors.bottom: parent.bottom
                width: parent.width

                visible: root.page === "services"
                active: root.popupVisible && visible
            }
        }
    }

    // A thin capsule filled from the bottom.
    component Meter: Rectangle {
        id: meter

        property real value
        property color fillColor

        width: 5
        height: 18
        radius: 2
        color: "#333333"
        clip: true

        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Math.max(meter.value > 0 ? width : 0, parent.height * Math.min(100, meter.value) / 100)
            radius: 2
            color: meter.fillColor

            // Each animation redraws the whole bar at the frame rate for
            // 400 ms of every 2 s sample (about 2% of a core with two
            // monitors), so the desktop skips them.
            Behavior on height {
                enabled: !Host.desktop
                NumberAnimation { duration: 400; easing.type: Easing.OutCubic }
            }

            Behavior on color {
                enabled: !Host.desktop
                ColorAnimation { duration: 400 }
            }
        }
    }
}
