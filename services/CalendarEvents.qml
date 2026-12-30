pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Calendar events from KOrganizer (Akonadi), through the corium-calendar
 * helper in helpers/calendar, which has to be built first (see helpers/README.md).
 *
 * fetch(from, to, callback) calls callback(result) with
 *   { events: [...], calendars: { <id>: { name, color } } }
 * or with null if the helper isn't running or the request failed. Each event
 * has uid, summary, location, allDay, start, end, days (YYYY-MM-DD strings)
 * and calendar (an id into calendars).
 *
 * `updated` fires whenever the events may have changed; fetch again then.
 *
 * sync() asks every calendar resource (Google, CalDAV, ...) to sync with its
 * server; `syncing` is true while one is. Resources that couldn't sync (not
 * configured, offline) end up in `syncProblems` as readable lines.
 */
Singleton {
    id: root

    readonly property string helperPath: Quickshell.shellDir + "/helpers/build/calendar/corium-calendar"

    // True once the helper has loaded the events and is answering requests.
    property bool ready: false

    property bool syncing: false
    property list<string> syncProblems: []

    signal updated()

    property int nextId: 1
    property var callbacks: ({})

    function isoDate(date) {
        return Qt.formatDate(date, "yyyy-MM-dd")
    }

    function fetch(from, to, callback) {
        if (!helper.running) {
            // It may have been built since: look again (quietly).
            root.startIfBuilt()
            callback(null)
            return
        }

        const id = root.nextId++
        root.callbacks[id] = callback
        helper.write(JSON.stringify({ id: id, from: isoDate(from), to: isoDate(to) }) + "\n")
    }

    function sync() {
        if (!helper.running)
            return
        root.syncProblems = []
        helper.write(JSON.stringify({ id: "sync", type: "sync" }) + "\n")
    }

    function finish(id, result) {
        const callback = root.callbacks[id]
        if (!callback)
            return
        delete root.callbacks[id]
        callback(result)
    }

    function failAll() {
        const pending = root.callbacks
        root.callbacks = {}
        for (const id in pending)
            pending[id](null)
    }

    function handle(line) {
        let message
        try {
            message = JSON.parse(line)
        } catch (e) {
            console.warn("CalendarEvents: unreadable helper output:", line)
            return
        }

        switch (message.type) {
        case "ready":
            root.ready = true
            root.updated()
            break
        case "changed":
            root.updated()
            break
        case "events": {
            const calendars = {}
            for (const calendar of message.calendars)
                calendars[calendar.id] = calendar
            root.finish(message.id, { events: message.events, calendars: calendars })
            break
        }
        case "syncing":
            root.syncing = message.syncing
            break
        case "error":
            console.warn("CalendarEvents:", message.message)
            if (message.id === "sync")
                root.syncProblems = [...root.syncProblems, message.message]
            else if (message.id !== undefined && message.id !== null)
                root.finish(message.id, null)
            break
        }
    }

    // Whether helpers/build/calendar/corium-calendar exists. It isn't built
    // where KOrganizer's Akonadi libraries aren't installed, and starting a
    // missing program made Quickshell log "Process failed to start" on every
    // retry, every 30 s, forever. So it's only started once it exists, and
    // looked for again every 5 minutes or when the clock asks for events.
    property bool built: false

    function startIfBuilt() {
        if (!helper.running && !builtCheck.running)
            builtCheck.running = true
    }

    Process {
        id: builtCheck

        command: ["test", "-x", root.helperPath]
        running: true
        onExited: exitCode => {
            root.built = exitCode === 0
            if (root.built && !helper.running)
                helper.running = true
        }
    }

    Timer {
        interval: 5 * 60 * 1000
        repeat: true
        running: !root.built && !helper.running
        onTriggered: root.startIfBuilt()
    }

    Process {
        id: helper

        // Long-running: setpriv stops it if the shell dies, which Quickshell doesn't do.
        command: ["setpriv", "--pdeathsig", "TERM", "--", root.helperPath, "serve"]
        // Started by builtCheck once the binary is there.
        stdinEnabled: true

        stdout: SplitParser {
            onRead: line => root.handle(line)
        }

        onRunningChanged: {
            if (running)
                return
            root.ready = false
            root.syncing = false
            root.failAll()
            restartTimer.start()
        }
    }

    // Bring the helper back if it crashes (checking it still exists).
    Timer {
        id: restartTimer
        interval: 30000
        onTriggered: root.startIfBuilt()
    }
}
