pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Wired (and any other) network interfaces, read from `ip` and /sys every
 * couple of seconds, with a rolling throughput history for the primary
 * interface. Read-only: whatever manages the links (dhcpcd on the desktop)
 * isn't touched. Used by the desktop's Network widget.
 */
Singleton {
    id: root

    readonly property int interval: 2000
    // Ten minutes of samples, like SystemStats.
    readonly property int historyLength: 300

    // [{ name, kind, up, carrier, speed, mac, ipv4: [], ipv6: [],
    //    rxRate, txRate (bytes/s), rxTotal, txTotal (bytes) }]
    // kind: "ethernet", "wifi", "vpn" or "other". Loopback, bridges and
    // container veths are left out.
    property var interfaces: []

    // The interface the default route goes through, or null.
    property var primary: null
    property string gateway: ""
    property var dns: []

    readonly property bool online: primary !== null && primary.carrier && primary.ipv4.length + primary.ipv6.length > 0

    // Primary interface throughput, bytes/s, oldest first.
    property var rxHistory: []
    property var txHistory: []

    // name → { rx, tx, time } from the previous sample.
    property var previous: ({})

    // "1.2 MB/s", "340 kB/s" (decimal units, as speeds usually are).
    function formatRate(bytesPerSecond) {
        const units = ["B/s", "kB/s", "MB/s", "GB/s"]
        let value = bytesPerSecond
        let unit = 0
        while (value >= 1000 && unit < units.length - 1) {
            value /= 1000
            unit++
        }
        return (value < 10 && unit > 0 ? value.toFixed(1) : Math.round(value)) + " " + units[unit]
    }

    // "1 Gb/s", "100 Mb/s"
    function formatSpeed(megabits) {
        if (megabits <= 0)
            return ""
        return megabits >= 1000 ? (megabits / 1000) + " Gb/s" : megabits + " Mb/s"
    }

    function push(history, value) {
        const next = history.length >= root.historyLength ? history.slice(1) : history.slice()
        next.push(value)
        return next
    }

    function kindOf(link, sys) {
        if (sys.wireless)
            return "wifi"
        if (link.link_type === "none" || /^(tun|tap|wg|ppp|gpd)/.test(link.ifname))
            return "vpn"
        if (link.link_type === "ether" && sys.physical)
            return "ethernet"
        return "other"
    }

    function parse(text) {
        const sections = text.split("\n--\n")
        let links = []
        try {
            links = JSON.parse(sections[0] || "[]")
        } catch (e) {
            console.warn("Could not parse ip output:", e)
            return
        }

        // name → { physical, wireless, speed }
        const sys = {}
        for (const line of (sections[1] ?? "").split("\n")) {
            const f = line.split("\t")
            if (f.length >= 4)
                sys[f[0]] = { physical: f[1] === "1", wireless: f[2] === "1", speed: parseInt(f[3], 10) || 0 }
        }

        let route = null
        try {
            route = (JSON.parse(sections[2] || "[]") ?? [])[0] ?? null
        } catch (e) {}

        const now = Date.now()
        const previous = root.previous
        const next = {}
        const result = []

        for (const link of links) {
            const name = link.ifname
            const info = sys[name] ?? { physical: false, wireless: false, speed: 0 }
            if (name === "lo" || /^(veth|br-|docker|virbr)/.test(name))
                continue
            const kind = kindOf(link, info)
            // Virtual leftovers nobody cares about (dummy, bond masters, …).
            if (kind === "other" && !info.physical)
                continue

            const rx = link.stats64?.rx?.bytes ?? 0
            const tx = link.stats64?.tx?.bytes ?? 0
            const old = previous[name]
            const seconds = old ? (now - old.time) / 1000 : 0
            next[name] = { rx: rx, tx: tx, time: now }

            const addresses = link.addr_info ?? []
            result.push({
                name: name,
                kind: kind,
                up: (link.flags ?? []).includes("UP"),
                carrier: (link.flags ?? []).includes("LOWER_UP"),
                speed: info.speed > 0 ? info.speed : 0,
                mac: link.address ?? "",
                ipv4: addresses.filter(a => a.family === "inet").map(a => a.local + "/" + a.prefixlen),
                ipv6: addresses.filter(a => a.family === "inet6" && a.scope === "global").map(a => a.local + "/" + a.prefixlen),
                rxRate: seconds > 0 ? Math.max(0, (rx - old.rx) / seconds) : 0,
                txRate: seconds > 0 ? Math.max(0, (tx - old.tx) / seconds) : 0,
                rxTotal: rx,
                txTotal: tx
            })
        }

        // Wired first, then Wi-Fi, then VPNs.
        const order = { ethernet: 0, wifi: 1, vpn: 2, other: 3 }
        result.sort((a, b) => order[a.kind] - order[b.kind] || a.name.localeCompare(b.name))

        root.previous = next
        root.interfaces = result
        root.gateway = route?.gateway ?? ""
        root.primary = result.find(i => i.name === route?.dev)
                       ?? result.find(i => i.kind === "ethernet" && i.carrier)
                       ?? null
        root.rxHistory = push(root.rxHistory, root.primary ? root.primary.rxRate : 0)
        root.txHistory = push(root.txHistory, root.primary ? root.primary.txRate : 0)
    }

    Process {
        id: reader

        // Links with addresses and counters, then per link whether it's a
        // physical device, wireless, and its speed, then the default route.
        command: ["sh", "-c",
                  "ip -j -s addr show\n"
                  + "echo --\n"
                  + "for d in /sys/class/net/*; do n=${d##*/}; "
                  + "p=0; [ -e \"$d/device\" ] && p=1; w=0; [ -e \"$d/wireless\" ] && w=1; "
                  + "s=$(cat \"$d/speed\" 2>/dev/null || echo 0); "
                  + "printf '%s\\t%s\\t%s\\t%s\\n' \"$n\" \"$p\" \"$w\" \"$s\"; done\n"
                  + "echo --\n"
                  + "ip -j route show default"]

        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }
    }

    Timer {
        interval: root.interval
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: reader.running = true
    }

    FileView {
        path: "/etc/resolv.conf"
        watchChanges: true
        onFileChanged: reload()

        onLoaded: {
            const servers = []
            for (const line of text().split("\n")) {
                const match = /^\s*nameserver\s+(\S+)/.exec(line)
                if (match)
                    servers.push(match[1])
            }
            root.dns = servers
        }
    }
}
