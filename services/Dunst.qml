pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * The dunst notification daemon's history and do-not-disturb state, for the
 * desktop's notification widget. dunst keeps showing the notifications; this
 * only reads its history (notifications that were closed or expired) and
 * drives it through `dunstctl`.
 *
 * Nothing is polled: one `gdbus monitor` on dunst's bus name reports every
 * change (dunst emits PropertiesChanged for historyLength, displayedLength,
 * paused, …), and each burst of lines triggers one reread.
 */
Singleton {
    id: root

    // Newest first: [{ id, appName, summary, body, iconPath, urgency, time }].
    // `body` is plain text (markup removed); `time` is a Date.
    property var history: []
    property bool paused: false
    // Notifications held back while paused.
    property int waiting: 0
    // dunst answered the last reread.
    property bool available: false

    // The newest id the user has seen (the popup was open); newer ones count
    // as unseen. Starts at the newest one present when the bar starts.
    property int seenId: -1
    readonly property int unseen: seenId < 0 ? 0 : history.filter(n => n.id > seenId).length

    function markSeen() {
        if (history.length > 0)
            seenId = Math.max(seenId, history[0].id)
    }

    // Markup as plain text: tags dropped, the usual entities decoded.
    function plain(text) {
        return text.replace(/<[^>]*>/g, "")
                   .replace(/&lt;/g, "<").replace(/&gt;/g, ">")
                   .replace(/&quot;/g, "\"").replace(/&apos;/g, "'").replace(/&#39;/g, "'")
                   .replace(/&amp;/g, "&")
                   .trim()
    }

    function parse(text) {
        const parts = text.split("\n--\n")
        let entries = []
        try {
            entries = JSON.parse(parts[0]).data[0]
        } catch (e) {
            root.available = false
            return
        }
        const status = (parts[1] ?? "").trim().split(/\s+/)
        // dunst stamps notifications with the monotonic clock (µs since
        // boot); the uptime read alongside turns that into wall-clock time.
        const uptime = parseFloat(status[0])
        const now = Date.now()
        const value = (entry, key, fallback) => entry[key] ? entry[key].data : fallback

        root.history = entries.map(entry => ({
            id: value(entry, "id", 0),
            appName: value(entry, "appname", ""),
            summary: root.plain(value(entry, "summary", "")),
            body: root.plain(value(entry, "body", "")),
            iconPath: value(entry, "icon_path", ""),
            urgency: value(entry, "urgency", "NORMAL"),
            time: new Date(now - (uptime - value(entry, "timestamp", 0) / 1e6) * 1000)
        })).sort((a, b) => b.id - a.id)
        root.paused = status[1] === "true"
        root.waiting = parseInt(status[2], 10) || 0
        root.available = true
        if (root.seenId < 0)
            root.markSeen()
    }

    function refresh() {
        if (!reader.running)
            reader.running = true
        else
            rereadAfter.restart()
    }

    function run(args) {
        Quickshell.execDetached(["dunstctl", ...args])
    }

    // Removes one from the history.
    function remove(id) {
        root.history = root.history.filter(n => n.id !== id)
        run(["history-rm", String(id)])
    }

    function clear() {
        root.history = []
        run(["history-clear"])
    }

    // Shows it again as a notification (dunst takes it out of the history).
    function reshow(id) {
        run(["history-pop", String(id)])
    }

    function setPaused(value) {
        root.paused = value
        run(["set-paused", value ? "true" : "false"])
    }

    Process {
        id: reader

        command: ["sh", "-c", "dunstctl history && echo -- && "
                  + "printf '%s %s %s\\n' \"$(cut -d' ' -f1 /proc/uptime)\" \"$(dunstctl is-paused)\" \"$(dunstctl count waiting)\""]

        stdout: StdioCollector {
            onStreamFinished: root.parse(text)
        }

        onExited: (exitCode) => {
            if (exitCode !== 0)
                root.available = false
        }
    }

    // A change while reading: read once more afterwards.
    Timer {
        id: rereadAfter
        interval: 300
        onTriggered: root.refresh()
    }

    // dunst's signals come in bursts; reread once per burst.
    Timer {
        id: debounce
        interval: 150
        onTriggered: root.refresh()
    }

    Process {
        id: monitor

        command: ["gdbus", "monitor", "--session", "--dest", "org.freedesktop.Notifications",
                  "--object-path", "/org/freedesktop/Notifications"]
        running: true

        stdout: SplitParser {
            onRead: debounce.restart()
        }

        // dunst restarted (or isn't running yet): try again shortly.
        onExited: restartMonitor.restart()
    }

    Timer {
        id: restartMonitor
        interval: 5000
        onTriggered: {
            monitor.running = true
            root.refresh()
        }
    }

    Component.onCompleted: refresh()
}
