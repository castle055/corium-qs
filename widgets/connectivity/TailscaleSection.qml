pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../utils"
import "../../services"

// The Tailscale card at the top of the VPN tab: on/off, this machine's
// address, the exit node, and the other devices (click one to copy its
// address). Hidden when tailscale isn't installed. See services/Tailscale.qml.
Rectangle {
    id: root

    // The popup is open and the VPN tab is shown.
    property bool active: false

    property string message: ""
    property bool messageIsError: false
    property bool showDevices: false

    implicitHeight: content.implicitHeight + 2 * Style.s(12)
    radius: Style.s(12)
    color: "#1c1c1c"

    function icon(codepoint) {
        return String.fromCodePoint(codepoint)
    }

    function showMessage(text, isError) {
        message = text
        messageIsError = isError
        if (!isError && text !== "")
            messageClear.restart()
    }

    function report(ok, errorMessage) {
        root.showMessage(ok ? "" : errorMessage, !ok)
    }

    function copy(text) {
        Tailscale.copy(text)
        showMessage("Copied " + text, false)
    }

    readonly property string statusText: {
        if (!Tailscale.daemonRunning)
            return "tailscaled isn't running"
        switch (Tailscale.pending) {
        case "up": return Tailscale.needsLogin ? "Waiting for you to sign in…" : "Connecting…"
        case "down": return "Disconnecting…"
        }
        if (Tailscale.needsLogin)
            return "Signed out"
        if (!Tailscale.running)
            return Tailscale.backendState === "Starting" ? "Connecting…" : "Off"
        const parts = [Tailscale.tailnet, Tailscale.self?.ips[0]].filter(s => s)
        return parts.length > 0 ? parts.join(" · ") : "Connected"
    }

    readonly property string devicesText: {
        const online = Tailscale.peers.filter(p => p.online).length
        const total = Tailscale.peers.length
        return (total === 1 ? "1 device" : total + " devices") + " · " + online + " online"
    }

    function lastSeen(peer) {
        if (peer.online || !peer.lastSeen)
            return ""
        const minutes = Math.floor((Date.now() - peer.lastSeen.getTime()) / 60000)
        if (minutes < 60)
            return minutes + " min ago"
        if (minutes < 48 * 60)
            return Math.floor(minutes / 60) + " h ago"
        return Math.floor(minutes / (24 * 60)) + " days ago"
    }

    onActiveChanged: {
        Tailscale.watching = active
        if (!active)
            showDevices = false
    }

    Timer {
        id: messageClear

        interval: 2500

        onTriggered: {
            if (!root.messageIsError)
                root.message = ""
        }
    }

    ColumnLayout {
        id: content

        x: Style.s(12)
        y: Style.s(12)
        width: parent.width - 2 * Style.s(12)
        spacing: Style.s(10)

        // Name, state and the switch.
        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(10)

            Text {
                textFormat: Text.PlainText
                text: root.icon(0xF0317)   // lan
                color: Tailscale.running ? "white" : "#aaaaaa"
                font.pixelSize: Style.f(18)

                SequentialAnimation on opacity {
                    running: Tailscale.pending === "up" || Tailscale.pending === "down"
                    loops: Animation.Infinite
                    alwaysRunToEnd: true

                    NumberAnimation { to: 0.3; duration: 500 }
                    NumberAnimation { to: 1; duration: 500 }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    textFormat: Text.PlainText
                    text: "Tailscale"
                    color: "white"
                    font.pixelSize: 13
                    font.bold: Tailscale.running
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true

                    text: root.statusText
                    color: "#777777"
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
            }

            Toggle {
                visible: !Tailscale.needsLogin || Tailscale.pending === "up"
                checked: Tailscale.pending === "up" || (Tailscale.running && Tailscale.pending !== "down")
                enabled: Tailscale.daemonRunning && Tailscale.pending === ""

                onToggled: {
                    root.showMessage("", false)
                    if (Tailscale.running)
                        Tailscale.down(root.report)
                    else
                        Tailscale.up(root.report)
                }
            }

            ActionButton {
                visible: Tailscale.needsLogin && Tailscale.pending === ""
                text: "Sign in"
                primary: true

                onClicked: {
                    root.showMessage("Finish signing in in your browser.", false)
                    Tailscale.up(root.report)
                }
            }
        }

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: !Tailscale.daemonRunning

            text: "Start it with: sudo systemctl enable --now tailscaled"
            color: "#ffaa00"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: Tailscale.running && Tailscale.health.length > 0

            text: Tailscale.health.join("\n")
            color: "#ffaa00"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: root.message !== ""

            text: root.message
            color: root.messageIsError ? "#ff5555" : "#aaaaaa"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        // This machine.
        DeviceRow {
            visible: Tailscale.running && Tailscale.self !== null
            peer: Tailscale.self
            detail: "This device"
        }

        // Exit node.
        RowLayout {
            Layout.fillWidth: true
            visible: Tailscale.running && Tailscale.exitNodes.length > 0
            spacing: Style.s(10)

            Text {
                textFormat: Text.PlainText
                text: "Exit node"
                color: "#aaaaaa"
                font.pixelSize: 12
            }

            ComboBox {
                id: exitNodeBox

                readonly property int currentExitIndex: {
                    const current = Tailscale.currentExitNode
                    return current ? Math.max(0, model.findIndex(o => o.value === current.id)) : 0
                }

                Layout.fillWidth: true

                textRole: "text"
                valueRole: "value"
                model: [{ value: "", text: "None (only tailnet traffic)" }].concat(
                           Tailscale.exitNodes.map(p => ({ value: p.id, text: p.name + (p.online ? "" : " (offline)") })))
                currentIndex: currentExitIndex
                enabled: Tailscale.pending === ""

                onActivated: function(index) {
                    const value = model[index].value
                    root.showMessage("", false)
                    Tailscale.setExitNode(Tailscale.exitNodes.find(p => p.id === value) ?? null, root.report)
                    currentIndex = Qt.binding(() => exitNodeBox.currentExitIndex)
                }
            }
        }

        // The other devices.
        Text {
            textFormat: Text.PlainText
            visible: Tailscale.running && Tailscale.peers.length > 0

            text: root.icon(root.showDevices ? 0xF0140 : 0xF0142) + " " + root.devicesText
            color: devicesMouse.containsMouse ? "white" : "#80bfff"
            font.pixelSize: 12

            MouseArea {
                id: devicesMouse

                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor

                onClicked: root.showDevices = !root.showDevices
            }
        }

        Flickable {
            id: deviceList

            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(contentHeight, 240)
            visible: Tailscale.running && root.showDevices && Tailscale.peers.length > 0

            contentHeight: deviceColumn.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            ScrollBar.vertical: ScrollBar {
                policy: deviceList.contentHeight > deviceList.height ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
            }

            Column {
                id: deviceColumn

                width: deviceList.width
                spacing: 2

                Repeater {
                    model: Tailscale.peers

                    delegate: DeviceRow {
                        required property var modelData

                        width: deviceColumn.width
                        peer: modelData
                        detail: {
                            const parts = [modelData.os, root.lastSeen(modelData)]
                            if (modelData.exitNode)
                                parts.unshift("Exit node")
                            return parts.filter(s => s).join(" · ")
                        }
                    }
                }
            }
        }
    }

    // A device: online dot, name, address. Click copies the address, the
    // button its MagicDNS name.
    component DeviceRow: Rectangle {
        id: row

        property var peer
        property string detail

        Layout.fillWidth: true
        implicitHeight: Style.s(40)
        radius: 6
        color: rowMouse.containsMouse ? "#2a2a2a" : "transparent"

        MouseArea {
            id: rowMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onClicked: {
                if (row.peer?.ips.length > 0)
                    root.copy(row.peer.ips[0])
            }
        }

        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: Style.s(6)
            anchors.rightMargin: 2
            spacing: Style.s(10)

            Rectangle {
                implicitWidth: 8
                implicitHeight: 8
                radius: 4
                color: row.peer?.online ? "#77dd77" : "#555555"
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true

                    text: row.peer?.name ?? ""
                    color: row.peer?.online ? "white" : "#aaaaaa"
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true
                    visible: text !== ""

                    text: row.detail
                    color: "#777777"
                    font.pixelSize: 10
                    elide: Text.ElideRight
                }
            }

            Text {
                textFormat: Text.PlainText
                text: row.peer?.ips[0] ?? ""
                color: "#aaaaaa"
                font.pixelSize: 11
                font.family: "monospace"
            }

            IconButton {
                visible: (row.peer?.dnsName ?? "") !== ""
                text: root.icon(0xF018F)   // content-copy
                textSize: 14
                implicitWidth: Style.s(28)
                implicitHeight: Style.s(28)

                onClicked: root.copy(row.peer.dnsName)
            }
        }
    }
}
