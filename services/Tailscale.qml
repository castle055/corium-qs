pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Tailscale: whether it's up, this machine's tailnet addresses, the other
 * devices, and the exit node.
 *
 * Unlike the profiles in Vpn.qml, Tailscale is a daemon (tailscaled) that
 * keeps its tun device whether it's up or down, so the state comes from
 * `tailscale status --json`, not from the interface. It's re-read when
 * `tailscale debug watch-ipn` prints anything (the daemon's change feed), and
 * every few seconds while the VPN tab is shown (`watching`), for devices
 * going on- and offline. Without tailscaled, watch-ipn exits and is retried
 * every 15 s.
 *
 * `tailscale up`, `down` and `set` don't need root once you're the operator:
 * `sudo tailscale set --operator=$USER`, once. Without that they fail with
 * "access denied", and the page says so.
 */
Singleton {
    id: root

    property bool installed: false
    // tailscaled answered the last status read.
    property bool daemonRunning: false

    // NoState, NeedsLogin, NeedsMachineAuth, Stopped, Starting, Running.
    property string backendState: ""
    readonly property bool running: backendState === "Running"
    readonly property bool needsLogin: backendState === "NeedsLogin" || backendState === "NeedsMachineAuth"
    property string authUrl: ""

    property string tailnet: ""
    property string magicDnsSuffix: ""
    // { name, dnsName, ips, os, online }
    property var self: null
    // [{ id, name, dnsName, ips, os, online, exitNode, exitNodeOption, lastSeen }],
    // online first, then by name.
    property var peers: []
    readonly property var exitNodes: peers.filter(p => p.exitNodeOption)
    readonly property var currentExitNode: peers.find(p => p.exitNode) ?? null
    // Messages tailscaled reports about itself ("not connected to the coordination server", …).
    property var health: []

    // "up", "down", "exit-node" while a command runs.
    property string pending: ""

    // Set by the VPN tab while it's shown.
    property bool watching: false

    // ------------------------------------------------------------------
    // Commands
    // ------------------------------------------------------------------

    // callback(ok, message)
    function up(callback) {
        // A first login prints the URL and waits for it: it opens in the
        // browser from the status read, and `up` returns once it's done.
        command("up", ["tailscale", "up"], callback)
    }

    function down(callback) {
        command("down", ["tailscale", "down"], callback)
    }

    // peer: one of exitNodes, or null for none.
    function setExitNode(peer, callback) {
        command("exit-node", ["tailscale", "set", "--exit-node=" + (peer ? peer.ips[0] : "")], callback)
    }

    function command(name, args, callback) {
        if (pending !== "")
            return
        pending = name
        run(args, (exitCode, stderr) => {
            pending = ""
            refresh()
            if (exitCode === 0)
                callback?.(true, "")
            else
                callback?.(false, failureMessage(stderr, exitCode))
        })
    }

    function failureMessage(stderr, exitCode) {
        if (/access denied|permission denied|operator/i.test(stderr))
            return "Tailscale needs you as its operator to change it. Run once:\n"
                   + "sudo tailscale set --operator=$USER"
        if (/failed to connect to local tailscaled|doesn't appear to be running/i.test(stderr))
            return "tailscaled isn't running: sudo systemctl enable --now tailscaled"
        const lines = stderr.split("\n").map(line => line.trim()).filter(line => line !== "")
        return lines.length > 0 ? lines[lines.length - 1] : "tailscale exited with code " + exitCode + "."
    }

    function copy(text) {
        run(["wl-copy", "--", text], () => {})
    }

    // ------------------------------------------------------------------
    // Status
    // ------------------------------------------------------------------

    function refresh() {
        if (!installed)
            return
        if (statusReader.running)
            refreshDebounce.restart()
        else
            statusReader.running = true
    }

    function shortName(dnsName, fallback) {
        // "laptop.tailnet-abc.ts.net." -> "laptop"
        const name = (dnsName ?? "").replace(/\.$/, "").split(".")[0]
        return name !== "" ? name : fallback
    }

    function device(node) {
        return {
            id: node.ID ?? node.PublicKey ?? "",
            name: shortName(node.DNSName, node.HostName ?? "?"),
            dnsName: (node.DNSName ?? "").replace(/\.$/, ""),
            ips: node.TailscaleIPs ?? [],
            os: node.OS ?? "",
            online: !!node.Online,
            exitNode: !!node.ExitNode,
            exitNodeOption: !!node.ExitNodeOption,
            lastSeen: node.LastSeen && !node.LastSeen.startsWith("0001") ? new Date(node.LastSeen) : null
        }
    }

    function apply(exitCode, stdout, stderr) {
        if (exitCode !== 0 && stdout.trim() === "") {
            daemonRunning = !/failed to connect|doesn't appear to be running/i.test(stderr)
            backendState = ""
            self = null
            peers = []
            health = []
            return
        }
        let status
        try {
            status = JSON.parse(stdout)
        } catch (e) {
            console.warn("Tailscale: could not parse status:", e)
            return
        }
        daemonRunning = true
        const previousUrl = authUrl
        backendState = status.BackendState ?? ""
        authUrl = status.AuthURL ?? ""
        tailnet = status.CurrentTailnet?.Name ?? ""
        magicDnsSuffix = status.CurrentTailnet?.MagicDNSSuffix ?? status.MagicDNSSuffix ?? ""
        self = status.Self ? device(status.Self) : null
        health = status.Health ?? []
        peers = Object.values(status.Peer ?? {})
                      .map(device)
                      .sort((a, b) => (b.online - a.online) || a.name.localeCompare(b.name))

        // `up` waiting for a first login: open the page once.
        if (pending === "up" && authUrl !== "" && authUrl !== previousUrl)
            Qt.openUrlExternally(authUrl)
    }

    Process {
        id: statusReader

        command: ["tailscale", "status", "--json"]

        stdout: StdioCollector {
            id: statusOut
        }

        stderr: StdioCollector {
            id: statusErr
        }

        onExited: function(exitCode) {
            root.apply(exitCode, statusOut.text, statusErr.text)
        }
    }

    Timer {
        id: refreshDebounce

        interval: 300

        onTriggered: root.refresh()
    }

    // Devices' online state and last seen while the tab is open.
    Timer {
        interval: 5000
        repeat: true
        running: root.watching && root.daemonRunning

        onTriggered: root.refresh()
    }

    onWatchingChanged: {
        if (watching)
            refresh()
    }

    // The change feed. It prints a JSON object (over several lines) per change.
    Process {
        id: watcher

        // Long-running: setpriv stops it if the shell dies, which Quickshell doesn't do.
        command: ["setpriv", "--pdeathsig", "TERM", "--", "tailscale", "debug", "watch-ipn", "--peer-patches=false"]
        running: root.installed

        stdout: SplitParser {
            onRead: refreshDebounce.restart()
        }

        onStarted: refreshDebounce.restart()
        onExited: {
            refreshDebounce.restart()
            watcherRestart.start()
        }
    }

    Timer {
        id: watcherRestart

        interval: 15000

        onTriggered: watcher.running = root.installed
    }

    Process {
        command: ["sh", "-c", "command -v tailscale"]
        running: true

        onExited: function(exitCode) {
            root.installed = exitCode === 0
        }
    }

    // callback(exitCode, stderr, stdout)
    function run(command, callback) {
        const operation = commandComponent.createObject(root, { command: command, callback: callback })
        operation.running = true
    }

    Component {
        id: commandComponent

        Process {
            id: operation

            property var callback

            stdout: StdioCollector {
                id: stdoutCollector
            }

            stderr: StdioCollector {
                id: stderrCollector
            }

            onExited: function(exitCode) {
                operation.callback(exitCode, stderrCollector.text, stdoutCollector.text)
                operation.destroy()
            }
        }
    }
}
