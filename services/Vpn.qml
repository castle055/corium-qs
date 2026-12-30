pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * VPN connections: the saved profiles, which are up, and connecting them.
 *
 * A profile is one VPN you can connect to. Types:
 *   globalprotect  Palo Alto GlobalProtect, through gpclient (SSO opens your
 *                  browser; password portals use username + password)
 *   openconnect    Other SSL VPNs openconnect speaks (AnyConnect, Fortinet,
 *                  Pulse, …), with a username and password
 *   wireguard      A wg-quick config in /etc/wireguard
 *
 * Each profile has its own network interface, and a profile counts as
 * connected while that interface exists. State comes from `ip -j link`,
 * refreshed on `ip monitor link`, not from the processes started here, so a
 * VPN brought up from a terminal with the same interface name shows too.
 *
 * Bringing a tunnel up or down needs root, so it goes through pkexec and the
 * corium-vpn helper (helpers/vpn), which must be installed in /usr/local/bin.
 * Passwords are passed on its stdin and never saved.
 *
 * Profiles are kept in vpn.json in the shell's state directory.
 */
Singleton {
    id: root

    readonly property string helper: "/usr/local/bin/corium-vpn"
    property bool helperInstalled: false

    // [{ id, name, type, interface, server, gateway, user, asGateway, hip, protocol }]
    property var profiles: []
    // The profile the quick toggle connects to.
    property string lastUsedId: ""

    // Names of the network interfaces that exist.
    property var links: []
    // interface -> Date it was first seen up (unknown for ones that were
    // already up when the shell started).
    property var connectedSince: ({})
    // profile id -> "connecting" | "disconnecting"
    property var pending: ({})

    readonly property var connectedProfiles: profiles.filter(p => links.includes(p.interface))
    readonly property bool anyConnected: connectedProfiles.length > 0
    readonly property bool anyPending: Object.keys(pending).length > 0
    readonly property var lastUsed: profiles.find(p => p.id === lastUsedId) ?? profiles[0] ?? null

    readonly property var types: [
        { value: "globalprotect", text: "GlobalProtect" },
        { value: "openconnect", text: "OpenConnect (AnyConnect, Fortinet, …)" },
        { value: "wireguard", text: "WireGuard" }
    ]

    // openconnect --protocol values the helper allows.
    readonly property var protocols: [
        { value: "anyconnect", text: "Cisco AnyConnect" },
        { value: "fortinet", text: "Fortinet" },
        { value: "pulse", text: "Pulse / Ivanti Connect Secure" },
        { value: "nc", text: "Juniper Network Connect" },
        { value: "f5", text: "F5 BIG-IP" },
        { value: "array", text: "Array Networks" }
    ]

    function typeLabel(type) {
        return types.find(t => t.value === type)?.text.replace(/ \(.*/, "") ?? type
    }

    function isConnected(profile) {
        return !!profile && links.includes(profile.interface)
    }

    function state(profile) {
        if (!profile)
            return "disconnected"
        return pending[profile.id] ?? (isConnected(profile) ? "connected" : "disconnected")
    }

    // A password has to be typed in before connecting.
    function needsPassword(profile) {
        return profile.type === "openconnect" || (profile.type === "globalprotect" && profile.user !== "")
    }

    // ------------------------------------------------------------------
    // Profiles
    // ------------------------------------------------------------------

    // Returns an error message, or "" if the profile can be saved.
    function validate(profile) {
        if (profile.name.trim() === "")
            return "Give the VPN a name."
        if (profile.type === "wireguard") {
            if (!/^[A-Za-z0-9_-]{1,15}$/.test(profile.interface))
                return "The config name is the part before .conf: up to 15 letters, digits, - or _."
        } else {
            if (!/^[A-Za-z0-9.:\/_%@~\[\]-]+$/.test(profile.server) || profile.server.startsWith("-"))
                return profile.type === "globalprotect" ? "Enter the portal address." : "Enter the server address."
        }
        if (profile.type === "openconnect" && profile.user === "")
            return "Enter your username."
        if (profile.user.startsWith("-") || (profile.gateway ?? "").startsWith("-"))
            return "Usernames and gateways can't start with -."
        const clash = profiles.find(p => p.id !== profile.id && p.interface === profile.interface)
        if (clash)
            return "“" + clash.name + "” already uses " + profile.interface + "."
        return ""
    }

    // fields: { name, type, server, gateway, user, asGateway, hip, protocol, interface }
    // (interface only for WireGuard). Returns the saved profile, or an error
    // string.
    function saveProfile(id, fields) {
        const existing = profiles.find(p => p.id === id)
        const profile = {
            id: existing?.id ?? String(Date.now()),
            name: (fields.name ?? "").trim(),
            type: fields.type,
            server: (fields.server ?? "").trim(),
            gateway: fields.type === "globalprotect" ? (fields.gateway ?? "").trim() : "",
            user: fields.type === "wireguard" ? "" : (fields.user ?? "").trim(),
            asGateway: fields.type === "globalprotect" && !!fields.asGateway,
            hip: fields.type === "globalprotect" && !!fields.hip,
            protocol: fields.type === "openconnect" ? fields.protocol : "",
            interface: ""
        }
        if (profile.type === "wireguard")
            profile.interface = (fields.interface ?? "").trim()
        else if (existing && existing.type !== "wireguard")
            profile.interface = existing.interface
        else
            profile.interface = freeInterface()

        const error = validate(profile)
        if (error !== "")
            return error
        if (existing && isConnected(existing))
            return "Disconnect before changing this VPN."

        profiles = existing
                   ? profiles.map(p => p.id === profile.id ? profile : p)
                   : profiles.concat([profile])
        save()
        return profile
    }

    function removeProfile(profile) {
        profiles = profiles.filter(p => p.id !== profile.id)
        if (lastUsedId === profile.id)
            lastUsedId = ""
        save()
    }

    // vpn0, vpn1, … for the tunnels gpclient and openconnect create.
    function freeInterface() {
        for (let n = 0; ; n++) {
            const name = "vpn" + n
            if (!profiles.some(p => p.interface === name) && !links.includes(name))
                return name
        }
    }

    // ------------------------------------------------------------------
    // Connecting
    // ------------------------------------------------------------------

    function setPending(profile, value) {
        const next = Object.assign({}, pending)
        if (value)
            next[profile.id] = value
        else
            delete next[profile.id]
        pending = next
    }

    // callback(ok, message)
    function connect(profile, password, callback) {
        if (pending[profile.id])
            return
        const command = ["pkexec", helper, "up", profile.type, profile.interface]
        switch (profile.type) {
        case "globalprotect":
            command.push(profile.server)
            if (profile.gateway !== "")
                command.push("--gateway", profile.gateway)
            if (profile.user !== "")
                command.push("--user", profile.user)
            if (profile.asGateway)
                command.push("--as-gateway")
            if (profile.hip)
                command.push("--hip")
            break
        case "openconnect":
            command.push(profile.protocol, profile.server, "--user", profile.user)
            break
        }

        lastUsedId = profile.id
        save()
        setPending(profile, "connecting")
        run(command, needsPassword(profile) ? password + "\n" : undefined, (exitCode, stderr) => {
            setPending(profile, null)
            refreshDebounce.restart()
            if (exitCode === 0)
                callback?.(true, "")
            else
                callback?.(false, failureMessage(profile, exitCode, stderr))
        })
    }

    function disconnect(profile, callback) {
        if (pending[profile.id])
            return
        setPending(profile, "disconnecting")
        run(["pkexec", helper, "down", profile.type, profile.interface], undefined, (exitCode, stderr) => {
            setPending(profile, null)
            refreshDebounce.restart()
            if (exitCode === 0)
                callback?.(true, "")
            else
                callback?.(false, failureMessage(profile, exitCode, stderr))
        })
    }

    function failureMessage(profile, exitCode, stderr) {
        if (/no authentication agent/i.test(stderr))
            return "No polkit authentication agent is running. Install the polkit rule from "
                   + "helpers/vpn, or start an agent (e.g. hyprpolkitagent)."
        if (exitCode === 126)
            return "Authentication was cancelled."
        if (exitCode === 127)
            return helperInstalled ? "Authentication failed." : "corium-vpn isn't installed. See helpers/README.md."

        // The last meaningful line; gpclient and openconnect log a lot.
        const lines = stderr.split("\n")
                            .map(line => line.replace(/^\[[^\]]*\]\s*/, "").replace(/\x1b\[[0-9;]*m/g, "").trim())
                            .filter(line => line !== "")
        const last = lines.length > 0 ? lines[lines.length - 1] : ""
        if (profile.type === "openconnect" && /fail|denied|invalid/i.test(stderr) && /auth|login|password/i.test(stderr))
            return "Sign-in failed. Check your username and password." + (last ? "\n" + last : "")
        return last !== "" ? last : "Couldn't connect (exit code " + exitCode + ")."
    }

    /*
     * callback({ ipv4: [], ipv6: [], dns: [], domains: [], allTraffic, routes })
     * for a connected profile. allTraffic: the default route goes through it;
     * routes: how many networks do otherwise.
     */
    function details(profile, callback) {
        const script = 'ip -j addr show dev "$1"; echo ===\n'
            + 'ip -j route show table all dev "$1"; echo ===\n'
            + 'ip -j -6 route show table all dev "$1"; echo ===\n'
            + 'resolvectl dns "$1" 2>/dev/null; echo ===\n'
            + 'resolvectl domain "$1" 2>/dev/null\n'

        run(["sh", "-c", script, "corium-vpn-info", profile.interface], undefined, (exitCode, stderr, stdout) => {
            const info = { ipv4: [], ipv6: [], dns: [], domains: [], allTraffic: false, routes: 0 }
            const [addrJson, routeJson, route6Json, dnsText, domainText] = stdout.split("===\n")
            try {
                const addresses = JSON.parse(addrJson)[0]?.addr_info ?? []
                info.ipv4 = addresses.filter(a => a.family === "inet").map(a => a.local + "/" + a.prefixlen)
                info.ipv6 = addresses.filter(a => a.family === "inet6" && a.scope === "global")
                                     .map(a => a.local)
            } catch (e) {}
            try {
                const routes = JSON.parse(routeJson).concat(JSON.parse(route6Json))
                                   .filter(r => r.type !== "local" && r.type !== "broadcast"
                                                && r.type !== "multicast" && !/^fe80:/.test(r.dst))
                // wg-quick and vpnc-script cover everything with default or with two halves.
                info.allTraffic = routes.some(r => ["default", "0.0.0.0/1", "128.0.0.0/1", "::/1", "8000::/1"]
                                                   .includes(r.dst))
                info.routes = routes.length
            } catch (e) {}
            // "Link 7 (vpn0): 10.1.1.1 10.1.1.2"
            const after = text => /:\s*(.*)$/.exec((text ?? "").trim())?.[1] ?? ""
            info.dns = after(dnsText).split(/\s+/).filter(s => s !== "").map(s => s.replace(/#.*/, ""))
            info.domains = after(domainText).split(/\s+/).filter(s => s !== "")
            callback(info)
        })
    }

    // ------------------------------------------------------------------
    // State file
    // ------------------------------------------------------------------

    function save() {
        stateFile.setText(JSON.stringify({ profiles: profiles, lastUsedId: lastUsedId }, null, 2))
    }

    // Read once, synchronously, before anything can use (and overwrite) the state.
    Component.onCompleted: {
        const text = stateFile.text()
        if (!text)
            return
        try {
            const saved = JSON.parse(text)
            profiles = (saved.profiles ?? []).filter(p => p && p.id && p.interface && p.type)
            lastUsedId = saved.lastUsedId ?? ""
        } catch (e) {
            console.warn("Could not read VPN profiles:", e)
        }
    }

    FileView {
        id: stateFile

        path: Quickshell.statePath("vpn.json")
        printErrors: false
        blockLoading: true

        onLoadFailed: function(error) {
            if (error !== FileViewError.FileNotFound)
                console.warn("Could not load VPN profiles:", error)
        }

        onSaveFailed: function(error) {
            console.warn("Could not save VPN profiles:", error)
        }
    }

    // ------------------------------------------------------------------
    // Processes
    // ------------------------------------------------------------------

    // callback(exitCode, stderr, stdout). input, if given, is written to stdin.
    // No timeout: signing in can take as long as the browser login does, and a
    // process running as root couldn't be stopped from here anyway.
    function run(command, input, callback) {
        const operation = commandComponent.createObject(root, {
            command: command,
            callback: callback,
            input: input ?? "",
            hasInput: input !== undefined
        })
        operation.running = true
    }

    Component {
        id: commandComponent

        Process {
            id: operation

            property var callback
            property string input
            property bool hasInput: false

            stdinEnabled: hasInput

            stdout: StdioCollector {
                id: stdoutCollector
            }

            stderr: StdioCollector {
                id: stderrCollector
            }

            onStarted: {
                if (hasInput) {
                    write(input)
                    stdinEnabled = false
                }
            }

            onExited: function(exitCode, exitStatus) {
                operation.callback(exitCode, stderrCollector.text, stdoutCollector.text)
                operation.destroy()
            }
        }
    }

    function apply(text) {
        let names
        try {
            names = JSON.parse(text).map(link => link.ifname)
        } catch (e) {
            console.warn("Vpn: could not parse ip -j link:", e)
            return
        }

        const since = Object.assign({}, connectedSince)
        for (const name of names) {
            if (!(name in since))
                since[name] = initialized ? new Date() : null
        }
        for (const name of Object.keys(since)) {
            if (!names.includes(name))
                delete since[name]
        }
        connectedSince = since
        links = names
        initialized = true
    }

    property bool initialized: false

    Process {
        id: reader

        command: ["ip", "-j", "link", "show"]

        stdout: StdioCollector {
            onStreamFinished: root.apply(text)
        }
    }

    // Also rerun when the VPN tab is shown, so installing the helper doesn't
    // need a restart.
    function checkHelper() {
        if (!helperCheck.running)
            helperCheck.running = true
    }

    Process {
        id: helperCheck

        command: ["test", "-x", root.helper]
        running: true

        onExited: function(exitCode) {
            root.helperInstalled = exitCode === 0
        }
    }

    // Doesn't print the current state, so read it once on start.
    Process {
        id: monitor

        // Long-running: setpriv stops it if the shell dies, which Quickshell doesn't do.
        command: ["setpriv", "--pdeathsig", "TERM", "--", "ip", "monitor", "link"]
        running: true

        stdout: SplitParser {
            onRead: refreshDebounce.restart()
        }

        onStarted: refreshDebounce.restart()
        onExited: monitorRestart.start()
    }

    Timer {
        id: monitorRestart

        interval: 3000

        onTriggered: monitor.running = true
    }

    Timer {
        id: refreshDebounce

        interval: 100

        onTriggered: {
            if (reader.running)
                restart()
            else
                reader.running = true
        }
    }
}
