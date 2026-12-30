pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Simple voice effects for calls (pitch, echo, reverb, underwater, radio,
// noise removal), applied by the EasyEffects instance that's already processing
// the microphone. Talks to EasyEffects' local server
// ($XDG_RUNTIME_DIR/EasyEffectsServer):
//
//   get_property:input:<plugin>:0:<key>          -> one reply line (or error_plugin_not_found)
//   set_property:input:<plugin>:0:<key>:<value>  -> no reply
//   load_preset:input:<name>                     -> no reply
//
// The effects need their plugins in EasyEffects' input chain; setUp() writes
// and loads a "corium-voice" input preset with all six (off), which replaces
// whatever chain was loaded. After that everything is live property writes.
//
// The bar keeps the effects' state itself (voice-effects.json in Quickshell's
// state directory), because EasyEffects only saves its settings on a clean
// exit: after a crash, a kill or a reboot it comes back with an older chain
// and older values. Whenever the bar connects to EasyEffects (bar start,
// EasyEffects restarted, retried every 3 s while disconnected) it restores
// the saved state, reloading the preset if the chain lost its plugins. While
// connected, refresh() adopts EasyEffects' state instead (so changes made in
// its window are kept) and saves it.
Singleton {
    id: root

    // ---- The effects ----

    // `plugin`: the EasyEffects plugin; `slider`: the one value the popup
    // shows, as { from, to, step, value (initial), format(v), apply(v)
    // -> [[key, value], …], read: key it's read back from, fromRead(x) -> v }.
    // `fixed`: settings written once at setup so the plugin sounds like the
    // effect's name.
    readonly property var definitions: [
        {
            id: "pitch", plugin: "pitch", label: "Pitch", icon: String.fromCodePoint(0xF075A), // music-note
            slider: {
                from: -12, to: 12, step: 1, value: 10,
                format: v => (v > 0 ? "+" : "") + Math.round(v) + " st",
                apply: v => [["semitones", Math.round(v)]],
                read: "semitones", fromRead: x => x
            }
        },
        {
            id: "echo", plugin: "delay", needs: "lsp", label: "Echo", icon: String.fromCodePoint(0xF0456), // repeat
            fixed: [["dryL", 0], ["dryR", 0], ["wetL", -6], ["wetR", -6]],
            slider: {
                from: 50, to: 600, step: 10, value: 250,
                format: v => Math.round(v) + " ms",
                apply: v => [["timeL", Math.round(v)], ["timeR", Math.round(v)]],
                read: "timeL", fromRead: x => x
            }
        },
        {
            id: "reverb", plugin: "reverb", needs: "calf", label: "Reverb", icon: String.fromCodePoint(0xF078D), // waves
            // `amount` is the wet level: -30 dB (a hint of room) to 0 dB.
            slider: {
                from: 0, to: 1, step: 0.01, value: 0.6,
                format: v => Math.round(v * 100) + "%",
                apply: v => [["amount", Math.round((-30 + 30 * v) * 10) / 10]],
                read: "amount", fromRead: x => Math.max(0, Math.min(1, (x + 30) / 30))
            }
        },
        {
            // A second filter instance: a steep low-pass, as if heard from
            // under water. The slider goes from muffled (1.2 kHz) to deep
            // (250 Hz), on a log scale so it moves evenly by ear.
            id: "underwater", plugin: "filter", index: 1, needs: "lsp", label: "Underwater", icon: String.fromCodePoint(0xF058C), // water
            fixed: [["type", 0], ["slope", 3], ["quality", 30]], // Low-pass, x4
            slider: {
                from: 0, to: 1, step: 0.01, value: 0.5,
                format: v => Math.round(v * 100) + "%",
                apply: v => [["frequency", Math.round(1200 * Math.pow(250 / 1200, v))]],
                read: "frequency", fromRead: x => Math.max(0, Math.min(1, Math.log(x / 1200) / Math.log(250 / 1200)))
            }
        },
        {
            id: "radio", plugin: "filter", needs: "lsp", label: "Radio", icon: String.fromCodePoint(0xF0439), // radio
            // A band-pass around 1.5 kHz: type 5 is "Band-pass", slope 1 is x2.
            fixed: [["type", 5], ["frequency", 1500], ["width", 2.5], ["slope", 1]]
        },
        {
            id: "denoise", plugin: "rnnoise", label: "Denoise", icon: String.fromCodePoint(0xF0068) // auto-fix
        }
    ]

    // LV2 plugin packages some effects need (`needs`), which EasyEffects
    // only lists as optional dependencies: without them it loads the plugin
    // as a pass-through and the effect does nothing. Pitch and Denoise are
    // built into EasyEffects.
    readonly property var pluginPackages: ({
        lsp: { bundle: "lsp-plugins.lv2", package: "lsp-plugins-lv2" },
        calf: { bundle: "calf.lv2", package: "calf" }
    })

    // Bundle keys found (in /usr/lib/lv2, /usr/local/lib/lv2 or ~/.lv2).
    property var bundlesFound: []

    // The package an effect needs and is missing, or "".
    function missingPackage(id) {
        const def = definitions.find(d => d.id === id)
        if (!def || !def.needs || bundlesFound.includes(def.needs))
            return ""
        return pluginPackages[def.needs].package
    }

    function available(id) {
        return missingPackage(id) === ""
    }

    Process {
        id: bundleCheck

        running: true
        command: ["sh", "-c",
            'for key in "$@"; do b=${key#*=}; for d in /usr/lib/lv2 /usr/local/lib/lv2 "$HOME/.lv2"; do [ -d "$d/$b" ] && { echo "${key%%=*}"; break; }; done; done',
            "sh"].concat(Object.keys(root.pluginPackages).map(k => k + "=" + root.pluginPackages[k].bundle))

        stdout: StdioCollector {
            onStreamFinished: root.bundlesFound = text.split("\n").filter(l => l !== "")
        }
    }

    // Live state, by effect id: { on: bool, value: real }.
    property var state: ({})

    function isOn(id) {
        return !!(state[id] && state[id].on)
    }

    function valueOf(id) {
        const def = definitions.find(d => d.id === id)
        return state[id] && state[id].value !== undefined ? state[id].value : (def.slider ? def.slider.value : 0)
    }

    readonly property int activeCount: definitions.filter(d => isOn(d.id)).length

    // ---- Status ----

    // easyeffects is on $PATH (the section is hidden otherwise).
    property bool installed: false
    // Connected to its server.
    readonly property bool running: socket.connected
    // Every effect's plugin is in the input chain.
    property bool ready: false
    // Effect ids whose plugin isn't in the chain.
    property var missing: []
    property bool settingUp: false
    property string error: ""

    // The effects were set up before: a missing chain is restored, not offered.
    readonly property bool wasSetUp: saved.setUp
    // Putting the saved state back after connecting.
    property bool restoring: false
    // Another input preset is loaded in EasyEffects (not after a restart:
    // then the bar restores its own). Setting up loads ours again.
    property bool otherPreset: false

    // Plugins in the input chain now (from EasyEffects' saved settings),
    // shown before setUp() replaces them.
    readonly property var currentChain: {
        const text = settingsFile.text()
        const section = text.split(/^\[/m).find(s => s.startsWith("StreamInputs]"))
        const line = section ? section.split("\n").find(l => l.startsWith("plugins=")) : null
        return line ? line.slice("plugins=".length).split(",").filter(p => p !== "") : []
    }

    FileView {
        id: settingsFile

        // Only with EasyEffects installed (a missing file logs a warning).
        path: root.installed ? Quickshell.env("HOME") + "/.config/easyeffects/db/easyeffectsrc" : ""
        watchChanges: true
        onFileChanged: reload()
    }

    // ---- Saved state ----

    FileView {
        id: savedFile

        path: Quickshell.statePath("voice-effects.json")
        // Read before the first connection restores from it.
        blockLoading: true

        adapter: JsonAdapter {
            id: saved

            // setUp() has run: the preset is ours to reload.
            property bool setUp: false
            // { id: { on: true, value } } for the effects that are on.
            property var effects: ({})
        }

        onAdapterUpdated: writeAdapter()

        onLoaded: root.savedLoaded()

        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound)
                writeAdapter()
            else
                console.warn("VoiceEffects: couldn't load the saved state:", error)
            root.savedLoaded()
        }

        onSaveFailed: error => console.warn("VoiceEffects: couldn't save the state:", error)
    }

    // The saved state has been read. Connecting before that waits for it, or
    // the restore would see nothing saved.
    property bool savedReady: false
    property bool restorePending: false

    function savedLoaded() {
        savedReady = true
        if (restorePending) {
            restorePending = false
            refresh(true)
        }
    }

    function save() {
        const effects = {}
        for (const def of definitions)
            if (isOn(def.id))
                effects[def.id] = def.slider ? { on: true, value: valueOf(def.id) } : { on: true }
        if (JSON.stringify(effects) !== JSON.stringify(saved.effects))
            saved.effects = effects
    }

    // The state to restore: saved effects on, everything else off at its
    // starting value.
    function desiredState() {
        const desired = {}
        for (const def of definitions) {
            const want = saved.effects[def.id]
            desired[def.id] = { on: !!(want && want.on) }
            if (def.slider)
                desired[def.id].value = want && want.on && want.value !== undefined ? want.value : def.slider.value
        }
        return desired
    }

    // ---- Requests ----

    Socket {
        id: socket

        path: root.socketPath
        // Connected by connectIfRunning(): a connect attempt with no
        // EasyEffects to answer logs a warning from Quickshell each time.

        parser: SplitParser {
            onRead: data => {
                const callback = root.pending.shift()
                if (callback)
                    callback(data.trim())
            }
        }

        onConnectedChanged: {
            root.pending = []
            if (connected) {
                root.restoreTries = 0
                if (root.savedReady)
                    root.refresh(true)
                else
                    root.restorePending = true
            } else {
                root.ready = false
            }
        }
    }

    readonly property string socketPath: Quickshell.env("XDG_RUNTIME_DIR") + "/EasyEffectsServer"

    // Connects only if EasyEffects is running and its server socket exists,
    // checked with a quick pgrep, so nothing is logged while it's down.
    function connectIfRunning() {
        if (!socket.connected && !runningCheck.running)
            runningCheck.running = true
    }

    Process {
        id: runningCheck

        command: ["sh", "-c", 'pgrep -x easyeffects >/dev/null && test -S "$1"', "sh", root.socketPath]
        onExited: exitCode => {
            if (exitCode === 0 && !socket.connected)
                socket.connected = true
        }
    }

    // Callbacks for get_property replies, in the order they were sent.
    property var pending: []

    function send(message) {
        if (!socket.connected)
            return false
        socket.write(message + "\n")
        socket.flush()
        return true
    }

    // An effect's plugin instance, as the server names it: "filter:1".
    function instance(def) {
        return def.plugin + ":" + (def.index || 0)
    }

    // Its name in presets and EasyEffects' chain: "filter#1".
    function chainName(def) {
        return def.plugin + "#" + (def.index || 0)
    }

    // A request with a one-line reply.
    function request(message, callback) {
        if (send(message))
            pending.push(callback)
    }

    function get(def, key, callback) {
        request("get_property:input:" + instance(def) + ":" + key, callback)
    }

    function set(def, key, value) {
        send("set_property:input:" + instance(def) + ":" + key + ":" + (typeof value === "boolean" ? String(value) : value))
    }

    // Reads every effect's state. Called when the Input page is shown, which
    // adopts EasyEffects' state (and saves it); and with `restore` on
    // connecting, which puts the saved state back instead.
    function refresh(restore) {
        if (!installed)
            installedCheck.running = true // it may have been installed since
        if (!bundleCheck.running)
            bundleCheck.running = true    // and so may the plugin packages
        if (!socket.connected) {
            connectIfRunning()
            return // refresh(true) runs once connected
        }
        const found = []
        const absent = []
        let replies = 0
        const expected = definitions.length * 2 + 1
        const next = {}
        // A plugin answering doesn't mean it's in the chain: EasyEffects keeps
        // the settings of plugins a later preset left out. What's loaded is
        // known from the last loaded preset: ours, or empty after it came
        // back without saving, or another one loaded in its window.
        let ours = false
        request("get_last_loaded_preset:input", reply => {
            ours = reply === root.presetName
            if (++replies === expected)
                finish()
        })
        for (const def of definitions) {
            get(def, "bypass", reply => {
                if (reply.startsWith("error"))
                    absent.push(def.id)
                else {
                    found.push(def.id)
                    next[def.id] = Object.assign({}, next[def.id], { on: reply !== "true" })
                }
                if (++replies === expected)
                    finish()
            })
            if (def.slider)
                get(def, def.slider.read, reply => {
                    const x = parseFloat(reply)
                    if (!isNaN(x))
                        next[def.id] = Object.assign({}, next[def.id], { read: def.slider.fromRead(x) })
                    if (++replies === expected)
                        finish()
                })
            else
                replies++
        }
        function finish() {
            root.otherPreset = !ours && absent.length === 0
            if (!ours && absent.length === 0)
                // Every plugin answers, but they aren't (all) in the chain.
                absent.push(...root.definitions.map(d => d.id))
            root.missing = absent
            if (restore) {
                root.restore(next, absent)
                return
            }
            // Off effects show their starting value: nothing is kept.
            for (const def of root.definitions)
                if (def.slider && next[def.id])
                    next[def.id].value = next[def.id].on ? next[def.id].read : def.slider.value
            root.state = next
            root.ready = absent.length === 0
            if (root.ready) {
                // All the plugins are there: set up (also when that was done
                // before this state file existed).
                saved.setUp = true
                root.save()
            }
        }
    }

    // Reloads of the preset tried since connecting (one is enough, unless
    // loading it failed).
    property int restoreTries: 0

    // Makes EasyEffects match the saved state. `current` is what refresh()
    // read. Writes keep to the pitch-safe order (see toggledAt): values
    // before un-bypassing, and only bypass when turning off.
    function restore(current, absent) {
        if (absent.length > 0) {
            ready = false
            if (saved.setUp && restoreTries++ < 2) {
                restoring = true
                loadPreset()
            } else {
                restoring = false
            }
            return
        }
        saved.setUp = true
        const desired = desiredState()
        const now = Date.now()
        const toggled = {}
        for (const def of definitions) {
            const want = desired[def.id]
            const have = current[def.id] || {}
            // Fixed settings too: they're lost with the rest when EasyEffects
            // comes back without saving. Writing them again is harmless.
            for (const [key, value] of def.fixed || [])
                set(def, key, value)
            if (want.on) {
                if (def.slider && (!have.on || have.read === undefined || Math.abs(have.read - want.value) > 0.005))
                    for (const [key, value] of def.slider.apply(want.value))
                        set(def, key, value)
                if (!have.on) {
                    set(def, "bypass", false)
                    toggled[instance(def)] = now
                }
            } else if (have.on) {
                set(def, "bypass", true)
                toggled[instance(def)] = now
            }
        }
        toggledAt = Object.assign({}, toggledAt, toggled)
        state = desired
        ready = true
        restoring = false
    }

    // When each plugin's bypass was last toggled (ms since the epoch).
    // EasyEffects 8.3.3 recreates the pitch plugin's SoundTouch object on a
    // worker thread after a bypass change without holding its lock, so a
    // pitch setting written in that moment uses the freed object and crashes
    // EasyEffects (Pitch::set_semitones -> AAFilter::calculateCoeffs). So:
    // values are only written before un-bypassing (the new object then reads
    // them), never right after a toggle; slider writes wait settleMs.
    property var toggledAt: ({})
    readonly property int settleMs: 300

    function setOn(id, on) {
        const def = definitions.find(d => d.id === id)
        if (!def || !ready || (on && !available(id)))
            return
        // Off resets the effect: the slider goes back to its starting
        // value, which is sent the next time it's turned on.
        const value = def.slider ? def.slider.value : undefined
        if (on && def.slider)
            for (const [key, v] of def.slider.apply(value))
                set(def, key, v)
        if (!on && queuedValues[id] !== undefined) {
            const queued = Object.assign({}, queuedValues)
            delete queued[id]
            queuedValues = queued
        }
        set(def, "bypass", !on)
        toggledAt = Object.assign({}, toggledAt, { [instance(def)]: Date.now() })
        state = Object.assign({}, state, { [id]: Object.assign({}, state[id], { on: on, value: value }) })
        save()
    }

    // Sliders send at most every 50 ms while dragged, and not within
    // settleMs of their plugin's bypass changing (see toggledAt).
    property var queuedValues: ({})

    function setValue(id, value) {
        if (!isOn(id))
            return
        state = Object.assign({}, state, { [id]: Object.assign({}, state[id], { value: value }) })
        queuedValues = Object.assign({}, queuedValues, { [id]: value })
        if (!valueTimer.running)
            valueTimer.start()
    }

    Timer {
        id: valueTimer

        interval: 50
        onTriggered: {
            const values = root.queuedValues
            const waiting = {}
            const now = Date.now()
            for (const id in values) {
                const def = root.definitions.find(d => d.id === id)
                if (now - (root.toggledAt[root.instance(def)] || 0) < root.settleMs) {
                    waiting[id] = values[id]
                    continue
                }
                for (const [key, value] of def.slider.apply(values[id]))
                    root.set(def, key, value)
            }
            root.queuedValues = waiting
            if (Object.keys(waiting).length > 0)
                restart()
            else
                root.save()
        }
    }

    function allOff() {
        for (const def of definitions)
            if (isOn(def.id))
                setOn(def.id, false)
    }

    // ---- Setting up ----

    readonly property string presetName: "corium-voice"
    readonly property string presetDir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share")
                                        + "/easyeffects/input"

    // First setup, from the section's button.
    function setUp() {
        if (settingUp || !socket.connected)
            return
        settingUp = true
        error = ""
        loadPreset()
    }

    // Writes the preset (every effect off) and loads it; afterLoad then
    // writes the fixed settings and restores the saved state.
    function loadPreset() {
        const preset = { input: { blocklist: [], plugins_order: [] } }
        // Noise removal first, so the other effects get a clean voice.
        const order = ["denoise", "radio", "underwater", "pitch", "echo", "reverb"]
        for (const id of order) {
            const def = definitions.find(d => d.id === id)
            const name = chainName(def)
            preset.input.plugins_order.push(name)
            preset.input[name] = { bypass: true }
        }

        writer.command = ["sh", "-c", 'mkdir -p "$1" && printf "%s\\n" "$2" > "$1/$3.json"',
                          "sh", presetDir, JSON.stringify(preset, null, 4), presetName]
        writer.running = true
    }

    Process {
        id: writer

        stderr: StdioCollector {
            id: writerErrors
        }

        onExited: function(exitCode) {
            if (exitCode !== 0) {
                root.error = "Couldn't write the preset: " + writerErrors.text.trim()
                root.settingUp = false
                root.restoring = false
                return
            }
            root.send("load_preset:input:" + root.presetName)
            // Loading is asynchronous and has no reply.
            afterLoad.start()
        }
    }

    // Loading is asynchronous and has no reply. 800 ms also lets the new
    // plugins (pitch's SoundTouch object) finish setting up before anything
    // is written to them.
    Timer {
        id: afterLoad

        interval: 800
        onTriggered: {
            if (root.settingUp)
                saved.setUp = true
            root.settingUp = false
            // Fixed settings, the saved effects, and starting values for the rest.
            root.refresh(true)
        }
    }

    Process {
        id: installedCheck

        command: ["sh", "-c", "command -v easyeffects"]
        running: true
        onExited: exitCode => {
            root.installed = exitCode === 0
            if (root.installed)
                root.connectIfRunning()
        }
    }

    function start() {
        Quickshell.execDetached(["easyeffects", "--service-mode", "--hide-window"])
    }

    // While disconnected (EasyEffects not running, or restarting after a
    // crash: systemd brings it back), check every 3 s; connecting restores
    // the saved state.
    Timer {
        interval: 3000
        repeat: true
        running: root.installed && !socket.connected
        onTriggered: root.connectIfRunning()
    }
}
