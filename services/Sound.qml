pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire

// Audio devices and app streams, from Quickshell's PipeWire integration, for
// the Audio widget: output and input devices, the apps playing or recording,
// which device each app uses, and whether an app has a microphone open.
Singleton {
    id: root

    // ---- Devices ----

    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var source: Pipewire.defaultAudioSource

    // Hardware and virtual outputs (EasyEffects' sink included), minus
    // DisplayPort audio, which the tablet's dock exposes but nothing uses.
    readonly property var sinks: Pipewire.nodes.values.filter(
        node => node.type === PwNodeType.AudioSink && !(node.description || "").includes("DisplayPort"))

    // Microphones and line inputs. PipeWire's internal sources (the raw
    // multi-channel Scarlett device, EasyEffects' source) are typed
    // "Untracked" by Quickshell, so this leaves them out.
    readonly property var sources: Pipewire.nodes.values.filter(
        node => node.type === PwNodeType.AudioSource)

    // ---- App streams ----

    // Our own recording streams: PwNodePeakMonitor and helpers/peak record a
    // node to measure it, and the microphone monitor records the microphone. (The monitor's
    // playback side is left in playbackStreams, as "Microphone monitor", so
    // its volume can be set like an app's.)
    function ours(node) {
        return node.name === "quickshell" || node.name === "corium-mic-monitor-capture"
            || node.name === "corium-peak"
            || node.properties["application.name"] === "Quickshell"
    }

    readonly property var playbackStreams: Pipewire.nodes.values.filter(
        node => node.type === PwNodeType.AudioOutStream && !ours(node))

    readonly property var recordingStreams: Pipewire.nodes.values.filter(
        node => node.type === PwNodeType.AudioInStream && !ours(node))

    // The device a stream plays to or records from, from its links (null
    // while it isn't linked, such as a paused browser tab). Not always one of
    // `sinks` or `sources`: apps record from EasyEffects' source, which
    // Quickshell doesn't type as a source.
    function deviceOf(stream) {
        const playback = stream.isSink
        for (const group of Pipewire.linkGroups.values) {
            const other = playback
                          ? (group.source === stream ? group.target : null)
                          : (group.target === stream ? group.source : null)
            if (other && !other.isStream)
                return other
        }
        return null
    }

    // EasyEffects (processing all output and input, its default) moves every
    // app back to its own sink and source, undoing moveStream.
    readonly property bool easyEffectsRouting: sinks.some(node => node.name === "easyeffects_sink")

    // Apps recording from a microphone right now. A stream recording what a
    // sink plays (screen recorders capturing desktop audio) doesn't count.
    readonly property var micUsers: recordingStreams.filter(stream => {
        for (const group of Pipewire.linkGroups.values)
            if (group.target === stream && group.source && !group.source.isSink)
                return true
        return false
    })

    readonly property bool micInUse: micUsers.length > 0

    // Every node above needs tracking for its volume, mute and properties.
    PwObjectTracker {
        objects: root.sinks.concat(root.sources, root.playbackStreams, root.recordingStreams)
    }

    // ---- Microphone monitor ----

    // Plays the default microphone through the default output, to hear
    // yourself, with pw-loopback. Quickshell doesn't kill a Process's child
    // when it exits, so it runs under `setpriv --pdeathsig`, which has the
    // kernel stop it if the shell dies; a config reload stops it through
    // Component.onDestruction. It records from a named source, so it's restarted
    // when the default microphone changes; with no microphone it waits for
    // one.
    property bool monitoring: false
    // Why the monitor turned itself off, shown under the microphone row.
    property string monitorError: ""
    // With EasyEffects processing the microphone, apps record from its
    // source, so the monitor does too: you hear yourself as others do,
    // voice effects included.
    readonly property var easyEffectsSource: Pipewire.nodes.values.find(node => node.name === "easyeffects_source") ?? null
    readonly property string monitorSource: easyEffectsSource ? easyEffectsSource.name : source ? source.name : ""

    onMonitoringChanged: {
        if (monitoring)
            monitorError = ""
        restartMonitor()
    }
    onMonitorSourceChanged: restartMonitor()

    // The running pw-loopback, if any. Each run is its own Process, so an old
    // run's exit (which arrives after a restart) can't be mistaken for the
    // new one failing.
    property var monitorRun: null

    function restartMonitor() {
        if (monitorRun) {
            monitorRun.stopping = true
            monitorRun.running = false
            monitorRun = null
        }
        if (monitoring && monitorSource !== "") {
            monitorRun = monitorComponent.createObject(root, { source: monitorSource })
            monitorRun.running = true
        }
    }

    // A config reload destroys this instance; don't leave the loopback playing.
    Component.onDestruction: {
        if (monitorRun) {
            monitorRun.stopping = true
            monitorRun.running = false
        }
    }

    Component {
        id: monitorComponent

        Process {
            id: run

            property string source
            property bool stopping: false

            command: ["setpriv", "--pdeathsig", "TERM", "--", "pw-loopback",
                "--name", "corium-mic-monitor",
                "--latency", "20",
                "--capture", source,
                "--capture-props", "node.name=corium-mic-monitor-capture node.description=\"Microphone monitor\"",
                "--playback-props", "node.name=corium-mic-monitor node.description=\"Microphone monitor\" "
                    + "media.name=\"Microphone monitor\" application.name=\"Microphone monitor\" "
                    + "application.icon-name=audio-input-microphone"]

            stderr: StdioCollector {
                id: runErrors
            }

            // Turn the button off if pw-loopback stops by itself (missing, or failed).
            onExited: function(exitCode) {
                if (!run.stopping && root.monitorRun === run) {
                    console.warn("Sound: microphone monitor stopped:", exitCode, runErrors.text.trim())
                    // 127: setpriv couldn't find pw-loopback.
                    root.monitorError = exitCode === 127
                        ? "Monitoring needs pw-loopback (in pipewire-audio), which isn't installed."
                        : "Monitoring stopped: " + (runErrors.text.trim() || "pw-loopback exited (" + exitCode + ").")
                    root.monitorRun = null
                    root.monitoring = false
                }
                run.destroy()
            }
        }
    }

    // ---- Volume ----

    // Device sliders go past 100% (PipeWire's software volume). The media
    // keys stop at 100% (`wpctl set-volume -l 1`).
    readonly property real maxVolume: 1.5

    // Sticks to 100% when dragged close to it, so it's easy to come back to.
    function snap(volume) {
        return Math.abs(volume - 1) < 0.03 ? 1 : volume
    }

    function volumeIcon(volume, muted) {
        if (muted)
            return "󰖁"
        if (volume <= 0.001)
            return "󰕿"
        if (volume < 0.5)
            return "󰖀"
        return "󰕾"
    }

    function micIcon(muted) {
        return muted ? "󰍭" : "󰍬"
    }

    // ---- Level meters ----

    // One clock for every LevelMeter: each samples its peak on the tick, so
    // they all redraw in the same frame, 20 times a second. Left to update
    // on their own peaks (~24/s each, unsynchronised) three meters redrew
    // the popup ~70 times a second and cost ~3% CPU instead of ~1%.
    property int meterUsers: 0
    property int meterTick: 0

    Timer {
        interval: 50
        repeat: true
        running: root.meterUsers > 0
        onTriggered: root.meterTick++
    }

    // ---- Names and icons ----

    // A device's short name, or its full description when another device in
    // the list has the same short name (both Scarlett inputs are
    // "Scarlett Solo USB").
    function deviceLabel(node, list) {
        if (!node)
            return ""
        const nick = node.nickname
        if (nick && list.filter(other => other.nickname === nick).length === 1)
            return nick
        return node.description || nick || node.name
    }

    function appName(stream) {
        return stream.properties["application.name"] || stream.description || stream.name
    }

    // What the stream is (a tab's title, "Playback"), when it says more than the app's name.
    function streamTitle(stream) {
        const title = stream.properties["media.name"] || ""
        return title.toLowerCase() === appName(stream).toLowerCase() ? "" : title
    }

    function appIcon(stream) {
        const props = stream.properties
        const name = props["application.icon-name"] || props["application.process.binary"] || appName(stream)
        const entry = name ? DesktopEntries.heuristicLookup(name) : null
        return Quickshell.iconPath(entry ? entry.icon : (name || "").toLowerCase(), "audio-x-generic")
    }

    // ---- Moving streams ----

    // Quickshell can't relink nodes, so this goes through pipewire-pulse,
    // whose stream index is the node's object.serial.
    function moveStream(stream, device) {
        const serial = stream.properties["object.serial"]
        if (serial === undefined || !device)
            return
        run(["pactl", stream.isSink ? "move-sink-input" : "move-source-output", String(serial), device.name])
    }

    function run(command) {
        const operation = commandComponent.createObject(root, { command: command })
        operation.running = true
    }

    Component {
        id: commandComponent

        Process {
            id: operation

            stderr: StdioCollector {
                id: stderrCollector
            }

            onExited: function(exitCode) {
                if (exitCode !== 0)
                    console.warn("Sound:", operation.command.join(" "), "failed:", stderrCollector.text.trim())
                operation.destroy()
            }
        }
    }
}
