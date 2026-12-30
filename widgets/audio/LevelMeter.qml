import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Pipewire
import "../../services"

// A thin live level bar for a device or app stream. PwNodePeakMonitor's peak
// is already on a perceptual (cube-root) scale, so it's drawn as is: green,
// amber past 60%, red past 90%. The monitor records the node to measure it,
// so it only runs while `active`, and the bar is sampled on Sound's shared
// meter clock rather than on every peak (see Sound.meterTick).
//
// Mono app streams go through helpers/peak/corium-peak instead: Quickshell
// 0.3.2's monitor can't match its stereo capture to a stream's one channel,
// so it drops every reading and logs an error for each buffer.
Item {
    id: meter

    property var node: null
    property bool active: false
    // Shows nothing while muted.
    property bool muted: false

    readonly property bool running: active && node !== null
    property real level: 0

    // An app stream without both front channels (mono): Quickshell's monitor
    // divides by the stream's per-channel volumes and needs every captured
    // channel (front left and right) among them. Devices skip that, so mono
    // microphones are fine.
    readonly property bool useHelper: {
        if (!node || !node.isStream || !node.audio)
            return false
        const channels = node.audio.channels
        return !(channels.includes(PwAudioChannel.FrontLeft) && channels.includes(PwAudioChannel.FrontRight))
    }

    implicitHeight: 6

    onRunningChanged: {
        Sound.meterUsers += running ? 1 : -1
        if (!running)
            level = 0
    }
    PwNodePeakMonitor {
        id: peakMonitor

        node: meter.useHelper ? null : meter.node
        enabled: meter.running && !meter.useHelper
    }

    // ---- Mono streams ----

    // Raw peak (linear amplitude, after the stream's volume) from the helper.
    property real helperPeak: 0

    readonly property bool helperWanted: running && useHelper
    readonly property string helperSerial: node && node.properties["object.serial"] !== undefined
                                           ? String(node.properties["object.serial"]) : ""

    onHelperWantedChanged: { helperFailures = 0; restartHelper() }
    onHelperSerialChanged: { helperFailures = 0; restartHelper() }

    // Runs in a row that exited without a reading. After three (python3 or
    // pw-record missing, say) it stops trying instead of respawning every
    // second while the meter shows.
    property int helperFailures: 0

    // Started by hand rather than by binding `running`: the stream's serial
    // can arrive after the meter starts, and a run started without it would
    // exit at once and never be retried. Each run is its own Process, so a
    // stopped run's late exit isn't taken for the current one failing.
    property var helperRun: null

    function restartHelper() {
        helperRetry.stop()
        if (helperRun) {
            helperRun.stopping = true
            helperRun.running = false
            helperRun = null
        }
        helperPeak = 0
        if (helperWanted && helperSerial !== "") {
            helperRun = helperComponent.createObject(meter, {
                command: ["setpriv", "--pdeathsig", "TERM", "--",
                          Quickshell.shellDir + "/helpers/peak/corium-peak", helperSerial]
            })
            helperRun.running = true
        }
    }

    Component.onDestruction: {
        if (running)
            Sound.meterUsers -= 1
        if (helperRun) {
            helperRun.stopping = true
            helperRun.running = false
        }
    }

    Component {
        id: helperComponent

        Process {
            id: run

            property bool stopping: false
            property bool readSomething: false

            stdout: SplitParser {
                onRead: data => {
                    run.readSomething = true
                    if (meter.helperRun === run)
                        meter.helperPeak = parseFloat(data) || 0
                }
            }

            // pw-record can stop when the stream relinks; try again shortly.
            onExited: {
                if (!run.stopping && meter.helperRun === run) {
                    meter.helperRun = null
                    meter.helperPeak = 0
                    meter.helperFailures = run.readSomething ? 0 : meter.helperFailures + 1
                    if (meter.helperFailures >= 3)
                        console.warn("LevelMeter: helpers/peak/corium-peak keeps failing (is python3 and pw-record installed?); no meter for this mono stream")
                    else if (meter.helperWanted)
                        helperRetry.restart()
                }
                run.destroy()
            }
        }
    }

    Timer {
        id: helperRetry

        interval: 1000
        onTriggered: meter.restartHelper()
    }

    // The same scaling as Quickshell's monitor: cube root, then undo the
    // stream's own volume so the meter shows what the app sends.
    function helperLevel() {
        const visual = Math.cbrt(helperPeak)
        const volume = node && node.audio ? node.audio.volume : 1
        return volume > 0 ? visual / volume : visual
    }

    Connections {
        target: Sound
        enabled: meter.running

        function onMeterTickChanged() {
            const peak = meter.useHelper ? meter.helperLevel() : peakMonitor.peak
            // In whole percent, so changes too small to see don't redraw.
            meter.level = meter.muted ? 0 : Math.round(Math.min(1, peak) * 100) / 100
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: "#262626"
    }

    Rectangle {
        width: Math.max(height, meter.level * parent.width)
        height: parent.height
        radius: height / 2
        visible: meter.level > 0.005
        color: meter.level > 0.9 ? "#ff7777" : meter.level > 0.6 ? "#ffcc66" : "#77dd88"
    }
}
