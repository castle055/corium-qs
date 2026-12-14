pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

/**
 * Temperatures from the kernel's hwmon sensors (/sys/class/hwmon) and, for
 * NVIDIA cards, `nvidia-smi`, sampled every few seconds with a rolling
 * history for the CPU and GPU. Used by the desktop's Temperatures widget.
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

    function parse(text) {
        let cpu = NaN
        const cpuDetails = []
        const drives = []
        const others = []
        let gpu = null

        for (const line of text.split("\n")) {
            const f = line.split("\t")
            if (f[0] === "T" && f.length >= 7) {
                // T, hwmon name, device model, sensor, label, millidegrees, high millidegrees
                const [, chip, model, sensor, rawLabel, value, high] = f
                const temp = parseInt(value, 10) / 1000
                if (isNaN(temp))
                    continue
                const label = rawLabel || sensor
                const highTemp = parseInt(high, 10) / 1000
                if (chip === "k10temp" || chip === "zenpower" || chip === "coretemp") {
                    const main = label === "Tctl" || label === "Tdie" || label.startsWith("Package")
                    if (main && isNaN(cpu))
                        cpu = temp
                    else
                        cpuDetails.push({ label: label, temp: temp })
                } else if (chip === "nvme" || chip === "drivetemp") {
                    // One per drive: its composite (overall) reading.
                    if (label === "Composite" || chip === "drivetemp")
                        drives.push({ name: model.trim() || chip, temp: temp, high: isNaN(highTemp) ? 0 : highTemp })
                } else if (chip !== "nvidia") {
                    others.push({ name: chipName(chip), label: label, temp: temp, high: isNaN(highTemp) ? 0 : highTemp })
                }
            } else if (f[0] === "G" && f.length >= 9) {
                const n = f.slice(1).map(v => v.trim())
                const number = v => {
                    const x = parseFloat(v)
                    return isNaN(x) ? -1 : x
                }
                gpu = {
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
        }

        // No main reading (only per-chiplet or per-core ones): the hottest.
        if (isNaN(cpu) && cpuDetails.length > 0)
            cpu = Math.max(...cpuDetails.map(d => d.temp))

        root.cpuTemp = cpu
        root.cpuDetails = cpuDetails
        root.gpu = gpu
        root.drives = drives
        root.others = others
        root.cpuHistory = push(root.cpuHistory, cpu)
        root.gpuHistory = push(root.gpuHistory, gpu ? gpu.temp : NaN)
    }

    Process {
        id: reader

        // One line per hwmon temperature, then one for the GPU.
        command: ["sh", "-c",
                  "for h in /sys/class/hwmon/hwmon*; do "
                  + "n=$(cat \"$h/name\" 2>/dev/null); m=$(cat \"$h/device/model\" 2>/dev/null); "
                  + "for t in \"$h\"/temp*_input; do [ -f \"$t\" ] || continue; b=${t%_input}; "
                  + "l=$(cat \"${b}_label\" 2>/dev/null); v=$(cat \"$t\" 2>/dev/null) || continue; "
                  + "x=$(cat \"${b}_crit\" 2>/dev/null || cat \"${b}_max\" 2>/dev/null); "
                  + "printf 'T\\t%s\\t%s\\t%s\\t%s\\t%s\\t%s\\n' \"$n\" \"$m\" \"${b##*/}\" \"$l\" \"$v\" \"$x\"; done; done\n"
                  + "command -v nvidia-smi >/dev/null && nvidia-smi --query-gpu="
                  + "name,temperature.gpu,utilization.gpu,fan.speed,power.draw,power.limit,memory.used,memory.total "
                  + "--format=csv,noheader,nounits 2>/dev/null | head -1 | sed 's/^/G, /; s/, /\\t/g'"]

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
}
