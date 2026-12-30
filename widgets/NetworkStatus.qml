pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "utils"
import "sysmon"
import "connectivity"
import "../services"

// Desktop: the network's state in the bar (a globe, crossed out when there's
// no connection, and a shield while a VPN is up, and
// the Tailscale glyph while Tailscale is on). The popup has two tabs:
// Network shows each interface's addresses, gateway, DNS and link speed, and
// a throughput graph (read-only, see services/Network.qml; dhcpcd manages the
// links); VPN is the tablet's VPN page (services/Vpn.qml).
BarPopupButton {
    id: root

    implicitWidth: barRow.implicitWidth + 2 * Host.buttonPadding
    implicitHeight: Host.barHeight

    // The VPN page has text fields.
    keyboardFocus: true

    // "network" or "vpn". Kept between openings.
    property string page: "network"

    onPopupVisibleChanged: {
        if (popupVisible)
            vpnPage.reset()
    }

    readonly property color downColor: "#80bfff"
    readonly property color upColor: "#77dd77"

    readonly property var primary: Network.primary

    function glyph(iface) {
        if (!iface)
            return String.fromCodePoint(0xF0201)   // ethernet-off
        if (iface.kind === "wifi")
            return String.fromCodePoint(0xF05A9)
        if (iface.kind === "vpn")
            return String.fromCodePoint(0xF0582)   // shield-lock-outline
        return String.fromCodePoint(iface.carrier ? 0xF0200 : 0xF0201)
    }

    function stateText(iface) {
        if (!iface.up)
            return "Disabled"
        if (!iface.carrier)
            return iface.kind === "ethernet" ? "Cable unplugged" : "Not connected"
        if (iface.ipv4.length + iface.ipv6.length === 0)
            return "No address"
        return "Connected"
    }

    function kindName(iface) {
        return { ethernet: "Wired", wifi: "Wi-Fi", vpn: "VPN", other: "Network" }[iface.kind]
    }

    // Throughput as 0–100 of the largest value in the window, so the graph
    // stays readable whether it's idle or downloading.
    readonly property real graphScale: Math.max(1024, ...Network.rxHistory, ...Network.txHistory)

    Row {
        id: barRow

        anchors.centerIn: parent
        spacing: 8

        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: String.fromCodePoint(Network.online ? 0xF059F : 0xF0A8E)   // web / web-off
            color: Network.online ? "white" : "gray"
            font.pixelSize: 18
        }

        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            visible: vpnPage.tunnelUp || Vpn.anyPending
            text: vpnPage.statusIcon
            color: vpnPage.tunnelUp ? "white" : "#aaaaaa"
            font.pixelSize: 18

            SequentialAnimation on opacity {
                running: Vpn.anyPending
                loops: Animation.Infinite
                alwaysRunToEnd: true

                NumberAnimation { to: 0.3; duration: 500 }
                NumberAnimation { to: 1; duration: 500 }
            }
        }

        TailscaleIndicator {
            anchors.verticalCenter: parent.verticalCenter
        }
    }

    popup: Rectangle {
        implicitWidth: Style.w(420)
        implicitHeight: content.implicitHeight + 2 * Style.s(18)
        color: "transparent"

        ColumnLayout {
            id: content

            x: Style.s(18)
            y: Style.s(18)
            width: parent.width - 2 * Style.s(18)
            spacing: Style.s(12)

            TabSwitcher {
                Layout.fillWidth: true
                model: [
                    { value: "network", label: String.fromCodePoint(0xF059F) + "  Network" },
                    { value: "vpn", label: vpnPage.statusIcon + "  VPN"
                                          + (Vpn.anyConnected ? " · " + Vpn.connectedProfiles.length : "") }
                ]
                current: root.page
                onActivated: value => root.page = value
            }

            VpnPage {
                id: vpnPage
                Layout.fillWidth: true
                visible: root.page === "vpn"
                active: root.popupVisible && visible
            }

            ColumnLayout {
                Layout.fillWidth: true
                visible: root.page === "network"
                spacing: Style.s(12)

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    visible: Network.interfaces.length === 0
                    text: "No network interfaces found."
                    color: "#aaaaaa"
                    font.pixelSize: 13
                }

                // Cards are updated in place on each reading.
                Repeater {
                    model: ScriptModel {
                        objectProp: "name"
                        values: Network.interfaces
                    }

                    delegate: Rectangle {
                        id: card

                        required property var modelData
                        readonly property var iface: modelData
                        readonly property bool isPrimary: root.primary !== null && root.primary.name === iface.name

                        Layout.fillWidth: true
                        implicitHeight: cardColumn.implicitHeight + 2 * Style.s(12)
                        radius: Style.s(12)
                        color: "#1c1c1c"

                        ColumnLayout {
                            id: cardColumn

                            x: Style.s(14)
                            y: Style.s(12)
                            width: parent.width - 2 * Style.s(14)
                            spacing: Style.s(8)

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: Style.s(12)

                                Text {
                                    textFormat: Text.PlainText
                                    text: root.glyph(card.iface)
                                    color: card.iface.carrier ? "white" : "gray"
                                    font.pixelSize: Style.f(22)
                                }

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing: 2

                                    Text {
                                        textFormat: Text.PlainText
                                        Layout.fillWidth: true
                                        text: root.kindName(card.iface) + " · " + card.iface.name
                                        color: "white"
                                        font.pixelSize: 15
                                        elide: Text.ElideRight
                                    }

                                    Text {
                                        textFormat: Text.PlainText
                                        Layout.fillWidth: true
                                        text: {
                                            const state = root.stateText(card.iface)
                                            const speed = card.iface.carrier ? Network.formatSpeed(card.iface.speed) : ""
                                            return speed ? state + " · " + speed : state
                                        }
                                        color: root.stateText(card.iface) === "Connected" ? "#77dd77" : "#aaaaaa"
                                        font.pixelSize: 12
                                    }
                                }
                            }

                            Rectangle {
                                Layout.fillWidth: true
                                height: 1
                                color: "#303030"
                            }

                            DetailRow {
                                label: "IPv4"
                                value: card.iface.ipv4.join("\n")
                            }

                            DetailRow {
                                label: "IPv6"
                                value: card.iface.ipv6.join("\n")
                            }

                            DetailRow {
                                label: "Gateway"
                                value: card.isPrimary ? Network.gateway : ""
                            }

                            DetailRow {
                                label: "DNS"
                                value: card.isPrimary ? Network.dns.join("\n") : ""
                            }

                            DetailRow {
                                label: "MAC"
                                value: card.iface.kind === "vpn" ? "" : card.iface.mac
                            }

                            DetailRow {
                                label: "Traffic"
                                value: "↓ " + SystemStats.formatBytes(card.iface.rxTotal)
                                       + "   ↑ " + SystemStats.formatBytes(card.iface.txTotal) + "  since boot"
                            }
                        }
                    }
                }

                GraphCard {
                    Layout.fillWidth: true
                    visible: root.primary !== null

                    title: "Throughput"
                    value: ""
                    details: root.primary ? [
                        { color: root.downColor, text: "↓ " + Network.formatRate(root.primary.rxRate) },
                        { color: root.upColor, text: "↑ " + Network.formatRate(root.primary.txRate) },
                        { color: "#555555", text: "scale " + Network.formatRate(root.graphScale) }
                    ] : []
                    capacity: Network.historyLength
                    series: [
                        { values: Network.rxHistory.map(v => 100 * v / root.graphScale), color: root.downColor },
                        { values: Network.txHistory.map(v => 100 * v / root.graphScale), color: root.upColor }
                    ]
                }
            }
        }
    }

    // A label and a value (several lines allowed); hidden when empty.
    // Text can be selected and copied.
    component DetailRow: RowLayout {
        id: row

        property string label
        property string value

        Layout.fillWidth: true
        visible: value.length > 0
        spacing: Style.s(12)

        Text {
            textFormat: Text.PlainText
            Layout.preferredWidth: Style.w(64)
            Layout.alignment: Qt.AlignTop
            text: row.label
            color: "#777777"
            font.pixelSize: 12
        }

        TextEdit {
            textFormat: TextEdit.PlainText
            Layout.fillWidth: true
            text: row.value
            readOnly: true
            selectByMouse: true
            color: "white"
            selectionColor: "#203040"
            font.pixelSize: 12
            font.features: { "tnum": 1 }
            wrapMode: TextEdit.WrapAnywhere
        }
    }
}
