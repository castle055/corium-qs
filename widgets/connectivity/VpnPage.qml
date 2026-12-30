pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../utils"
import "../../services"

// The VPN tab of the connectivity popup: Tailscale (TailscaleSection.qml),
// the saved VPNs, a page per VPN, and a form for adding or editing one.
ColumnLayout {
    id: root

    // The popup is open and this tab is shown.
    property bool active: false

    spacing: Style.s(12)

    // "list", "details" (one VPN) or "edit" (adding or editing one).
    property string page: "list"
    property string selectedId: ""
    readonly property var selected: Vpn.profiles.find(p => p.id === selectedId) ?? null
    // Editing selected, or adding a new VPN when false.
    property bool editingExisting: false
    property bool confirmRemove: false

    // Vpn.details() for the selected VPN while it's connected.
    property var connectionInfo: null

    property string message: ""
    property bool messageIsError: false

    function icon(codepoint) {
        return String.fromCodePoint(codepoint)
    }

    // A tunnel carries traffic: a profile is connected, or Tailscale sends
    // everything through an exit node. (Tailscale merely being up doesn't
    // count: it only reaches the tailnet.)
    readonly property var tailscaleExitNode: Tailscale.running ? Tailscale.currentExitNode : null
    readonly property bool tunnelUp: Vpn.anyConnected || tailscaleExitNode !== null

    // Also shown in the bar and on the quick toggle.
    readonly property string statusIcon: icon(tunnelUp ? 0xF099D : 0xF099E)

    // For the quick toggle.
    readonly property string shortStatus: {
        const connecting = Vpn.profiles.find(p => Vpn.state(p) === "connecting")
        if (connecting)
            return "Connecting…"
        if (Vpn.connectedProfiles.length === 1)
            return Vpn.connectedProfiles[0].name
        if (Vpn.connectedProfiles.length > 1)
            return Vpn.connectedProfiles.length + " connected"
        return Vpn.profiles.length === 0 ? "Not set up" : "Off"
    }

    readonly property string statusText: {
        const names = Vpn.connectedProfiles.map(p => p.name)
        if (tailscaleExitNode)
            names.push(tailscaleExitNode.name + " (Tailscale exit node)")
        if (names.length > 0)
            return "Connected to " + names.join(", ")
        return Vpn.profiles.length === 0 ? "No VPNs yet" : "Not connected"
    }

    function stateLabel(profile) {
        switch (Vpn.state(profile)) {
        case "connecting": return profile.type === "globalprotect" && !Vpn.needsPassword(profile)
                                  ? "Signing in…" : "Connecting…"
        case "disconnecting": return "Disconnecting…"
        case "connected": return "Connected"
        }
        return ""
    }

    function subtitle(profile) {
        if (profile.type === "wireguard")
            return "WireGuard · /etc/wireguard/" + profile.interface + ".conf"
        const type = profile.type === "openconnect"
                     ? Vpn.protocols.find(p => p.value === profile.protocol)?.text ?? profile.protocol
                     : Vpn.typeLabel(profile.type)
        return type + " · " + profile.server
    }

    function showMessage(text, isError) {
        message = text
        messageIsError = isError
    }

    function backToList() {
        page = "list"
        confirmRemove = false
        passwordField.text = ""
        showMessage("", false)
    }

    function openDetails(profile) {
        selectedId = profile.id
        confirmRemove = false
        passwordField.text = ""
        showMessage("", false)
        page = "details"
        refreshConnectionInfo()
    }

    function refreshConnectionInfo() {
        connectionInfo = null
        const profile = selected
        if (page === "details" && Vpn.isConnected(profile))
            Vpn.details(profile, info => {
                if (root.selectedId === profile.id)
                    root.connectionInfo = info
            })
    }

    // The addresses and routes settle a moment after the interface appears.
    Connections {
        target: Vpn

        function onLinksChanged() {
            connectionInfoDelay.restart()
        }
    }

    Timer {
        id: connectionInfoDelay

        interval: 1500

        onTriggered: root.refreshConnectionInfo()
    }

    function connectProfile(profile) {
        if (Vpn.needsPassword(profile) && passwordField.text === "") {
            if (page !== "details" || selectedId !== profile.id)
                openDetails(profile)
            showMessage("Enter your password.", true)
            passwordField.forceActiveFocus()
            return
        }
        const password = passwordField.text
        passwordField.text = ""
        showMessage(profile.type === "globalprotect" && !Vpn.needsPassword(profile)
                    ? "Finish signing in in your browser." : "", false)
        Vpn.connect(profile, password, (ok, errorMessage) => {
            if (ok)
                root.showMessage("", false)
            else
                root.showMessage(errorMessage, true)
        })
    }

    function disconnectProfile(profile) {
        showMessage("", false)
        Vpn.disconnect(profile, (ok, errorMessage) => {
            if (!ok)
                root.showMessage(errorMessage, true)
        })
    }

    // Clicking a VPN in the list.
    function activate(profile) {
        if (Vpn.state(profile) !== "disconnected" || Vpn.needsPassword(profile))
            openDetails(profile)
        else
            connectProfile(profile)
    }

    /*
     * The quick toggle: disconnects whatever is connected, or connects the
     * last used VPN. showPage() is called when that needs this tab (to type a
     * password, or to add a first VPN).
     */
    function toggle(showPage) {
        if (Vpn.anyPending)
            return
        if (Vpn.anyConnected) {
            for (const profile of Vpn.connectedProfiles)
                disconnectProfile(profile)
            return
        }
        const profile = Vpn.lastUsed
        if (!profile) {
            openEditor(null)
            showPage()
        } else if (Vpn.needsPassword(profile)) {
            openDetails(profile)
            showPage()
            passwordField.forceActiveFocus()
        } else {
            connectProfile(profile)
        }
    }

    // ------------------------------------------------------
    // Editing
    // ------------------------------------------------------

    function openEditor(profile) {
        editingExisting = profile !== null
        if (profile)
            selectedId = profile.id
        const p = profile ?? { name: "", type: "globalprotect", server: "", gateway: "", user: "",
                               asGateway: false, hip: false, protocol: "anyconnect", interface: "" }
        nameField.text = p.name
        typeBox.currentIndex = Math.max(0, Vpn.types.findIndex(t => t.value === p.type))
        serverField.text = p.server
        gatewayField.text = p.gateway
        userField.text = p.user
        protocolBox.currentIndex = Math.max(0, Vpn.protocols.findIndex(t => t.value === p.protocol))
        wireguardField.text = p.type === "wireguard" ? p.interface : ""
        asGatewayToggle.checked = p.asGateway
        hipToggle.checked = p.hip
        showMessage("", false)
        page = "edit"
    }

    function saveEditor() {
        const result = Vpn.saveProfile(editingExisting ? selectedId : "", {
            name: nameField.text,
            type: typeBox.currentValue,
            server: serverField.text,
            gateway: gatewayField.text,
            user: userField.text,
            protocol: protocolBox.currentValue,
            interface: wireguardField.text,
            asGateway: asGatewayToggle.checked,
            hip: hipToggle.checked
        })
        if (typeof result === "string") {
            showMessage(result, true)
            return
        }
        openDetails(result)
    }

    function cancelEditor() {
        if (editingExisting && selected)
            openDetails(selected)
        else
            backToList()
    }

    function removeSelected() {
        if (!confirmRemove) {
            confirmRemove = true
            return
        }
        Vpn.removeProfile(selected)
        backToList()
    }

    // Called when the popup opens.
    function reset() {
        if (page !== "edit")
            backToList()
    }

    onActiveChanged: {
        if (active)
            Vpn.checkHelper()
    }

    // ------------------------------------------------------
    // Header
    // ------------------------------------------------------

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        leftPadding: 4
        text: root.statusText
        color: "#aaaaaa"
        font.pixelSize: 13
        elide: Text.ElideRight
    }

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: !Vpn.helperInstalled

        text: "Connecting needs the corium-vpn helper installed in /usr/local/bin. "
              + "See helpers/README.md in the shell's folder."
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
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    // ------------------------------------------------------
    // Tailscale
    // ------------------------------------------------------

    TailscaleSection {
        Layout.fillWidth: true
        visible: root.page === "list" && Tailscale.installed
        active: root.active && visible
    }

    // ------------------------------------------------------
    // VPN list
    // ------------------------------------------------------

    Text {
        textFormat: Text.PlainText
        Layout.fillWidth: true
        visible: root.page === "list" && Vpn.profiles.length === 0

        text: "Add the VPNs you use: GlobalProtect, other SSL VPNs that OpenConnect "
              + "supports (AnyConnect, Fortinet, …), or a WireGuard config."
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    Flickable {
        id: profileList

        Layout.fillWidth: true
        Layout.preferredHeight: Math.min(contentHeight, 300)
        visible: root.page === "list" && Vpn.profiles.length > 0

        contentHeight: profileColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        ScrollBar.vertical: ScrollBar {
            policy: profileList.contentHeight > profileList.height
                    ? ScrollBar.AsNeeded
                    : ScrollBar.AlwaysOff
        }

        Column {
            id: profileColumn

            width: profileList.width
            spacing: 2

            Repeater {
                model: Vpn.profiles

                delegate: Rectangle {
                    id: profileRow

                    required property var modelData

                    readonly property string state: Vpn.state(modelData)

                    width: profileColumn.width
                    height: Style.s(48)
                    radius: 6

                    color: rowMouse.containsMouse
                           ? "#353535"
                           : state === "connected" ? "#292929" : "transparent"

                    MouseArea {
                        id: rowMouse

                        anchors.fill: parent
                        hoverEnabled: true

                        onClicked: root.activate(profileRow.modelData)
                    }

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: Style.s(10)
                        anchors.rightMargin: 4
                        spacing: Style.s(10)

                        Text {
                            textFormat: Text.PlainText
                            text: root.icon(profileRow.state === "connected" ? 0xF099D : 0xF0498)
                            color: profileRow.state === "connected" ? "white" : "#aaaaaa"
                            font.pixelSize: Style.f(16)

                            SequentialAnimation on opacity {
                                running: profileRow.state === "connecting"
                                         || profileRow.state === "disconnecting"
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
                                Layout.fillWidth: true

                                text: profileRow.modelData.name
                                color: "white"
                                font.pixelSize: 13
                                font.bold: profileRow.state === "connected"
                                elide: Text.ElideRight
                            }

                            Text {
                                textFormat: Text.PlainText
                                Layout.fillWidth: true

                                text: root.subtitle(profileRow.modelData)
                                color: "#777777"
                                font.pixelSize: 10
                                elide: Text.ElideRight
                            }
                        }

                        Text {
                            textFormat: Text.PlainText
                            text: root.stateLabel(profileRow.modelData)
                            color: "#aaaaaa"
                            font.pixelSize: 10
                        }

                        IconButton {
                            text: root.icon(0xF0142)
                            textSize: Style.f(16)
                            implicitWidth: Style.s(28)
                            implicitHeight: Style.s(28)

                            onClicked: root.openDetails(profileRow.modelData)
                        }
                    }
                }
            }
        }
    }

    LinkText {
        visible: root.page === "list"
        leftPadding: 4
        text: root.icon(0xF0415) + "  Add VPN…"

        onClicked: root.openEditor(null)
    }

    // ------------------------------------------------------
    // VPN page
    // ------------------------------------------------------

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.page === "details" && root.selected !== null
        spacing: Style.s(12)

        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(10)

            IconButton {
                text: root.icon(0xF0141)

                onClicked: root.backToList()
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true

                    text: root.selected?.name ?? ""
                    color: "white"
                    font.pixelSize: 15
                    font.bold: true
                    elide: Text.ElideRight
                }

                Text {
                    textFormat: Text.PlainText
                    Layout.fillWidth: true

                    text: {
                        const profile = root.selected
                        if (!profile)
                            return ""
                        const state = root.stateLabel(profile)
                        return root.subtitle(profile) + (state !== "" ? " · " + state : "")
                    }
                    color: "#aaaaaa"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: root.selected !== null && Vpn.needsPassword(root.selected)
                     && Vpn.state(root.selected) === "disconnected"
            spacing: Style.s(6)

            FieldLabel {
                text: "Password for " + (root.selected?.user ?? "")
            }

            PasswordField {
                id: passwordField

                Layout.fillWidth: true

                onAccepted: root.connectProfile(root.selected)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Style.s(8)

            ActionButton {
                readonly property string state: Vpn.state(root.selected)

                text: state === "connected" || state === "disconnecting" ? "Disconnect" : "Connect"
                primary: state === "disconnected" || state === "connecting"
                enabled: state === "connected" || state === "disconnected"

                onClicked: state === "connected"
                           ? root.disconnectProfile(root.selected)
                           : root.connectProfile(root.selected)
            }

            ActionButton {
                text: "Edit"
                enabled: Vpn.state(root.selected) === "disconnected"

                onClicked: root.openEditor(root.selected)
            }

            ActionButton {
                text: root.confirmRemove ? "Confirm remove" : "Remove"
                danger: true
                enabled: Vpn.state(root.selected) === "disconnected"

                onClicked: root.removeSelected()
            }

            Item {
                Layout.fillWidth: true
            }
        }

        // Connection details
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: detailsGrid.implicitHeight + 2 * Style.s(12)
            visible: root.connectionInfo !== null && Vpn.isConnected(root.selected)
            radius: Style.s(12)
            color: "#1c1c1c"

            GridLayout {
                id: detailsGrid

                x: Style.s(12)
                y: Style.s(12)
                width: parent.width - 2 * Style.s(12)
                columns: 2
                columnSpacing: Style.s(16)
                rowSpacing: Style.s(6)

                Repeater {
                    model: {
                        const info = root.connectionInfo
                        const profile = root.selected
                        if (!info || !profile)
                            return []
                        // Label, value, label, value… for the two-column grid.
                        const cells = []
                        const add = (label, value) => {
                            if (value !== undefined && value !== null && value !== "")
                                cells.push({ text: label, isLabel: true }, { text: String(value), isLabel: false })
                        }
                        add("Interface", profile.interface)
                        for (const address of info.ipv4)
                            add("IP address", address)
                        for (const address of info.ipv6)
                            add("IPv6", address)
                        add("DNS", info.dns.join(", "))
                        add("Search domains", info.domains.join(", "))
                        add("Traffic", info.allTraffic
                                       ? "All traffic"
                                       : info.routes === 1 ? "1 network" : info.routes + " networks")
                        const since = Vpn.connectedSince[profile.interface]
                        if (since)
                            add("Since", since.toLocaleTimeString(Qt.locale(), "HH:mm"))
                        return cells
                    }

                    delegate: Text {
                        required property var modelData

                        Layout.fillWidth: !modelData.isLabel
                        text: modelData.text
                        color: modelData.isLabel ? "#aaaaaa" : "white"
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }
                }
            }
        }

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: root.confirmRemove

            text: "This only removes it from this list. Nothing is signed out or "
                  + "deleted on the server" + (root.selected?.type === "wireguard"
                                               ? ", and the WireGuard config stays in /etc/wireguard."
                                               : ".")
            color: "#ffaa00"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }
    }

    // ------------------------------------------------------
    // Add / edit form
    // ------------------------------------------------------

    ColumnLayout {
        Layout.fillWidth: true
        visible: root.page === "edit"
        spacing: Style.s(6)

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: Style.s(6)
            spacing: Style.s(10)

            IconButton {
                text: root.icon(0xF0141)

                onClicked: root.cancelEditor()
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true

                text: root.editingExisting ? "Edit " + (root.selected?.name ?? "VPN") : "Add VPN"
                color: "white"
                font.pixelSize: 15
                font.bold: true
                elide: Text.ElideRight
            }
        }

        FieldLabel {
            text: "Name"
        }

        InputField {
            id: nameField

            Layout.fillWidth: true

            placeholderText: "Work, University, Home server…"
        }

        FieldLabel {
            text: "Type"
        }

        ComboBox {
            id: typeBox

            Layout.fillWidth: true

            textRole: "text"
            valueRole: "value"
            model: Vpn.types
        }

        // GlobalProtect and OpenConnect

        FieldLabel {
            visible: typeBox.currentValue === "openconnect"
            text: "Protocol"
        }

        ComboBox {
            id: protocolBox

            Layout.fillWidth: true

            visible: typeBox.currentValue === "openconnect"
            textRole: "text"
            valueRole: "value"
            model: Vpn.protocols
        }

        FieldLabel {
            visible: typeBox.currentValue !== "wireguard"
            text: typeBox.currentValue === "globalprotect" ? "Portal" : "Server"
        }

        InputField {
            id: serverField

            Layout.fillWidth: true

            visible: typeBox.currentValue !== "wireguard"
            placeholderText: "vpn.example.com"
        }

        FieldLabel {
            visible: typeBox.currentValue !== "wireguard"
            text: typeBox.currentValue === "globalprotect" ? "Username (only without SSO)" : "Username"
        }

        InputField {
            id: userField

            Layout.fillWidth: true

            visible: typeBox.currentValue !== "wireguard"
            placeholderText: "Username"
        }

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: typeBox.currentValue !== "wireguard"

            text: typeBox.currentValue === "globalprotect"
                  ? "Leave it empty if signing in opens a web page (SSO): it opens in your "
                    + "browser. With a username, you're asked for the password when connecting."
                  : "You're asked for the password when connecting; it isn't saved. Logins that "
                    + "need more than a password (a code, a web page) won't work here."
            color: "#777777"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        FieldLabel {
            visible: typeBox.currentValue === "globalprotect" && !asGatewayToggle.checked
            text: "Gateway (optional)"
        }

        InputField {
            id: gatewayField

            Layout.fillWidth: true

            visible: typeBox.currentValue === "globalprotect" && !asGatewayToggle.checked
            placeholderText: "The first one that works"
        }

        OptionRow {
            visible: typeBox.currentValue === "globalprotect"
            title: "Connect to a gateway directly"
            detail: "The address above is a gateway, not a portal."

            Toggle {
                id: asGatewayToggle

                onToggled: checked = !checked
            }
        }

        OptionRow {
            visible: typeBox.currentValue === "globalprotect"
            title: "Send a HIP report"
            detail: "Only if the VPN refuses to connect without one."

            Toggle {
                id: hipToggle

                onToggled: checked = !checked
            }
        }

        // WireGuard

        FieldLabel {
            visible: typeBox.currentValue === "wireguard"
            text: "Config name"
        }

        InputField {
            id: wireguardField

            Layout.fillWidth: true

            visible: typeBox.currentValue === "wireguard"
            placeholderText: "wg0"
        }

        Text {
            textFormat: Text.PlainText
            Layout.fillWidth: true
            visible: typeBox.currentValue === "wireguard"

            text: "The config is read from /etc/wireguard/" + (wireguardField.text.trim() || "wg0")
                  + ".conf, which only root can change. Create it there with wg-quick's usual format."
            color: "#777777"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: Style.s(6)
            spacing: Style.s(8)

            ActionButton {
                text: "Save"
                primary: true

                onClicked: root.saveEditor()
            }

            ActionButton {
                text: "Cancel"

                onClicked: root.cancelEditor()
            }

            Item {
                Layout.fillWidth: true
            }
        }
    }

    // ------------------------------------------------------------------
    // Helper components
    // ------------------------------------------------------------------

    component LinkText: Text {
        id: link

        signal clicked()

        color: linkMouse.containsMouse ? "white" : "#80bfff"
        font.pixelSize: 12

        MouseArea {
            id: linkMouse

            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor

            onClicked: link.clicked()
        }
    }

    component FieldLabel: Text {
        color: "#aaaaaa"
        font.pixelSize: 12
    }

    // A title and explanation, with a control (the children) on the right.
    component OptionRow: RowLayout {
        id: option

        property string title
        property string detail
        default property alias control: controlSlot.data

        Layout.fillWidth: true
        Layout.topMargin: 4
        spacing: Style.s(12)

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 2

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: option.title
                color: "white"
                font.pixelSize: 13
            }

            Text {
                textFormat: Text.PlainText
                Layout.fillWidth: true
                text: option.detail
                color: "#aaaaaa"
                font.pixelSize: 11
                wrapMode: Text.Wrap
            }
        }

        Item {
            id: controlSlot

            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
        }
    }
}
