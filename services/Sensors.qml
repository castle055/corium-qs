pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Temperatures from the kernel's hwmon sensors (/sys/class/hwmon) and, for
 * NVIDIA cards, `nvidia-smi`, sampled every few seconds with a rolling
 * history for the CPU and GPU. Used by the desktop's Temperatures widget and
 * the system monitor's GPU memory graph (desktop only).
 *
 * The CPU temperature on AMD comes from the k10temp driver (Tctl, and Tccd*
 * per chiplet), on Intel from coretemp (Package id 0). If neither is loaded,
 * cpuTemp stays NaN and cpuAvailable false.
 */
Singleton {
    id: root

    readonly property int interval: 3000
    // Ten minutes of samples.
    readonly property int historyLength: 200

    property real cpuTemp: NaN
    readonly property bool cpuAvailable: !isNaN(cpuTemp)
    // [{ label, temp }]: per-chiplet / per-core readings besides the main one.
    property var cpuDetails: []

    // null if there's no NVIDIA GPU (or nvidia-smi fails).
    // { name, temp, utilization, fan, power, powerLimit, memoryUsed, memoryTotal }
    // Memory in MiB, power in W, utilization and fan in %.
    property var gpu: null
    readonly property real gpuTemp: gpu ? gpu.temp : NaN

    // [{ name, temp, high }]: NVMe and other drives.
    property var drives: []
    // [{ name, label, temp, high }]: everything else hwmon reports.
    property var others: []

    // °C, oldest first; NaN where there was no reading.
    property var cpuHistory: []
    property var gpuHistory: []
    // GPU memory in use, 0–100, sampled with the temperatures.
    property var gpuMemoryHistory: []

    // What a hwmon chip is, for the chips whose name doesn't say.
    function chipName(chip) {
        if (/^r8169|^e1000|^igb|^igc|^atlantic|^tg3/.test(chip))
            return "Ethernet controller"
        if (/^iwlwifi|^ath|^mt7/.test(chip))
            return "Wi-Fi card"
        if (chip === "acpitz")
            return "Motherboard (ACPI)"
        if (chip === "amdgpu")
            return "GPU"
        if (/^nct|^it87|^asus/.test(chip))
            return "Motherboard (" + chip + ")"
        return chip
    }

    function push(history, value) {
        const next = history.length >= root.historyLength ? history.slice(1) : history.slice()
        next.push(value)
        return next
    }

    // From hwmon: `grep -H .` output, one "path:value" line per file.
    function parse(text) {
        // hwmonN → { chip, model, sensors: { tempK: { input, label, crit, max } } }
        const chips = {}
        for (const line of text.split("\n")) {
            const match = /^\/sys\/class\/hwmon\/(hwmon\d+)\/(?:device\/)?([^/:]+):(.*)$/.exec(line)
            if (!match)
                continue
            const [, hwmon, file, value] = match
            const chip = chips[hwmon] ?? (chips[hwmon] = { chip: "", model: "", sensors: {} })
            if (file === "name") {
                chip.chip = value.trim()
            } else if (file === "model") {
                chip.model = value.trim()
            } else {
                const sensor = /^(temp\d+)_(input|label|crit|max)$/.exec(file)
                if (sensor)
                    (chip.sensors[sensor[1]] ?? (chip.sensors[sensor[1]] = {}))[sensor[2]] = value.trim()
            }
        }

        let cpu = NaN
        const cpuDetails = []
        const drives = []
        const others = []

        for (const hwmon of Object.keys(chips).sort(naturalOrder)) {
            const { chip, model, sensors } = chips[hwmon]
            for (const name of Object.keys(sensors).sort(naturalOrder)) {
                const reading = sensors[name]
                const temp = parseInt(reading.input, 10) / 1000
                if (isNaN(temp))
                    continue
                const label = reading.label || name
                const high = parseInt(reading.crit ?? reading.max, 10) / 1000
                // Limits past 200 °C are placeholders, not real limits.
                const highTemp = isNaN(high) || high > 200 ? 0 : high
                if (chip === "k10temp" || chip === "zenpower" || chip === "coretemp") {
                    const main = label === "Tctl" || label === "Tdie" || label.startsWith("Package")
                    if (main && isNaN(cpu))
                        cpu = temp
                    else
                        cpuDetails.push({ label: label, temp: temp })
                } else if (chip === "nvme" || chip === "drivetemp") {
                    // One per drive: its composite (overall) reading.
                    if (label === "Composite" || chip === "drivetemp")
                        drives.push({ name: model || chip, temp: temp, high: highTemp })
                } else if (chip !== "nvidia") {
                    others.push({ name: chipName(chip), label: label, temp: temp, high: highTemp })
                }
            }
        }

        // No main reading (only per-chiplet or per-core ones): the hottest.
        if (isNaN(cpu) && cpuDetails.length > 0)
            cpu = Math.max(...cpuDetails.map(d => d.temp))

        root.cpuTemp = cpu
        root.cpuDetails = cpuDetails
        root.drives = drives
        root.others = others
        root.cpuHistory = push(root.cpuHistory, cpu)
        root.gpuHistory = push(root.gpuHistory, root.gpu ? root.gpu.temp : NaN)
        root.gpuMemoryHistory = push(root.gpuMemoryHistory, root.gpu && root.gpu.memoryTotal > 0
                                     ? 100 * root.gpu.memoryUsed / root.gpu.memoryTotal : 0)
    }

    // "temp2" before "temp10", "hwmon2" before "hwmon10".
    function naturalOrder(a, b) {
        return parseInt(a.replace(/\D+/g, ""), 10) - parseInt(b.replace(/\D+/g, ""), 10)
    }

    // One CSV line from nvidia-smi.
    function parseGpu(line) {
        const n = line.split(",").map(v => v.trim())
        if (n.length < 8)
            return
        const number = v => {
            const x = parseFloat(v)
            return isNaN(x) ? -1 : x
        }
        root.gpu = {
            name: n[0],
            temp: number(n[1]),
            utilization: number(n[2]),
            fan: number(n[3]),
            power: number(n[4]),
            powerLimit: number(n[5]),
            memoryUsed: number(n[6]),
            memoryTotal: number(n[7])
        }
    }

    // All hwmon files in one go: no process per sensor.
    Process {
        id: reader

        command: ["sh", "-c",
                  "cd /sys/class/hwmon && exec grep -sH . "
                  + "/sys/class/hwmon/hwmon*/name /sys/class/hwmon/hwmon*/device/model "
                  + "/sys/class/hwmon/hwmon*/temp*_input /sys/class/hwmon/hwmon*/temp*_label "
                  + "/sys/class/hwmon/hwmon*/temp*_crit /sys/class/hwmon/hwmon*/temp*_max"]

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

    // nvidia-smi is slow to start, so it runs once and prints a line every
    // interval. Restarted if it exits (driver reload); with no NVIDIA GPU it
    // fails at once and is tried again only every minute.
    Process {
        id: gpuReader

        // Long-running: setpriv stops it if the shell dies, which Quickshell doesn't do.
        command: ["setpriv", "--pdeathsig", "TERM", "--", "sh", "-c", "command -v nvidia-smi >/dev/null || exit 127; exec nvidia-smi --query-gpu="
                  + "name,temperature.gpu,utilization.gpu,fan.speed,power.draw,power.limit,memory.used,memory.total "
                  + "--format=csv,noheader,nounits -lms " + root.interval]
        running: true

        stdout: SplitParser {
            onRead: (line) => root.parseGpu(line)
        }

        onExited: {
            root.gpu = null
            gpuRestart.restart()
        }
    }

    Timer {
        id: gpuRestart
        interval: 60000
        onTriggered: gpuReader.running = true
    }
}
