import QtQuick
import Quickshell.Services.Pipewire
import "../utils"
import "../../services"

// The Output or Input page of the Audio popup: the default device's volume,
// mute and live level, the devices to pick from, and the apps playing or
// recording, each with its own volume and level.
Column {
    id: page

    // false: output (sinks and playback apps); true: input (sources and recording apps).
    property bool input: false
    // Whether the page is on screen; the level meters only run then.
    property bool active: false

    readonly property var node: input ? Sound.source : Sound.sink
    readonly property var devices: input ? Sound.sources : Sound.sinks
    readonly property var streams: input ? Sound.recordingStreams : Sound.playbackStreams

    readonly property bool hasAudio: !!(node && node.audio)
    readonly property bool muted: hasAudio && node.audio.muted

    spacing: Style.sectionSpacing

    function icon(volume, muted) {
        return input ? Sound.micIcon(muted) : Sound.volumeIcon(volume, muted)
    }

    // ---- Volume ----

    Row {
        width: parent.width
        spacing: Style.s(10)

        // Mute toggle; on the tablet as tall as the slider so it's as easy to hit.
        Rectangle {
            id: muteButton

            width: Style.compact ? Style.iconButtonSize : volumeSlider.height
            height: width
            radius: height / 2

            color: muteMouse.pressed
                   ? "#505050"
                   : page.muted ? (muteMouse.containsMouse ? "#5a2e2e" : "#4a2626")
                   : muteMouse.containsMouse ? "#4a4a4a" : "#404040"

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: page.icon(volumeSlider.value, page.muted)
                color: page.muted ? "#ff7777" : "white"
                font.pixelSize: Style.iconSize
            }

            MouseArea {
                id: muteMouse

                anchors.fill: parent
                hoverEnabled: Style.hover
                cursorShape: Style.cursor
                onClicked: {
                    if (page.hasAudio)
                        page.node.audio.muted = !page.node.audio.muted
                }
            }
        }

        FillSlider {
            id: volumeSlider

            width: parent.width - muteButton.width - parent.spacing
                   - (monitorButton.visible ? monitorButton.width + parent.spacing : 0)
            anchors.verticalCenter: parent.verticalCenter

            from: 0
            to: Sound.maxVolume
            marker: 1

            // Dimmed while muted; moving it still sets the volume.
            opacity: page.muted ? 0.5 : 1

            value: page.hasAudio ? page.node.audio.volume : 0

            icon: page.icon(value, page.muted)
            label: page.hasAudio ? Math.round(value * 100) + "%" : "--"

            onMoved: {
                if (page.hasAudio)
                    page.node.audio.volume = Sound.snap(value)
            }
        }

        // Input only: hear the microphone through the current output.
        Rectangle {
            id: monitorButton

            visible: page.input
            width: muteButton.width
            height: width
            radius: height / 2
            opacity: page.hasAudio ? 1 : 0.4

            color: monitorMouse.pressed ? (Sound.monitoring ? Style.accentPressed : "#505050")
                 : Sound.monitoring ? Style.accent
                 : monitorMouse.containsMouse ? "#4a4a4a" : "#404040"

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: "󰋋"
                color: Sound.monitoring ? "#202020" : "white"
                font.pixelSize: Style.iconSize
            }

            MouseArea {
                id: monitorMouse

                anchors.fill: parent
                enabled: page.hasAudio
                hoverEnabled: Style.hover
                cursorShape: Style.cursor
                onClicked: Sound.monitoring = !Sound.monitoring
            }
        }
    }

    Text {
        textFormat: Text.PlainText
        visible: page.input && !Sound.monitoring && Sound.monitorError !== ""
        width: parent.width
        text: Sound.monitorError
        color: "#ff7777"
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    Text {
        textFormat: Text.PlainText
        visible: page.input && Sound.monitoring
        width: parent.width
        text: "󰋋  Monitoring: you hear this microphone as others do"
              + (VoiceEffects.activeCount > 0 ? ", effects included" : "")
              + ". Use headphones, or the speakers feed back into it."
        color: "#ffaa00"
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    // ---- Level ----

    LevelMeter {
        // Under the slider's track.
        x: muteButton.width + Style.s(10)
        width: volumeSlider.availableWidth
        implicitHeight: Style.compact ? 4 : 6
        node: page.node
        active: page.active
        muted: page.muted
    }

    // ---- Voice effects (input) ----

    VoiceEffectsSection {
        visible: page.input && VoiceEffects.installed
        width: parent.width
        active: page.input && page.active
    }

    // ---- Devices ----

    Text {
        textFormat: Text.PlainText
        text: page.input ? "Input" : "Output"
        color: "#aaaaaa"
        font.pixelSize: 12
    }

    Column {
        width: parent.width
        spacing: 4

        Text {
            textFormat: Text.PlainText
            visible: page.devices.length === 0
            text: page.input ? "No microphones" : "No outputs"
            color: "#777777"
            font.pixelSize: 13
        }

        Repeater {
            model: page.devices

            // One large row per device, so it can be picked with a single tap.
            delegate: Rectangle {
                id: deviceRow

                required property var modelData

                readonly property bool current: modelData === page.node

                width: parent.width
                height: Style.rowHeight
                radius: Style.radius

                color: deviceMouse.pressed
                       ? "#404040"
                       : deviceRow.current ? "#292929"
                       : deviceMouse.containsMouse ? Style.hoverColor : "transparent"

                MouseArea {
                    id: deviceMouse

                    anchors.fill: parent
                    hoverEnabled: Style.hover
                    cursorShape: Style.cursor

                    onClicked: {
                        if (page.input)
                            Pipewire.preferredDefaultAudioSource = deviceRow.modelData
                        else
                            Pipewire.preferredDefaultAudioSink = deviceRow.modelData
                    }
                }

                Text {
                    id: checkIcon
                    textFormat: Text.PlainText

                    anchors.right: parent.right
                    anchors.rightMargin: Style.s(14)
                    anchors.verticalCenter: parent.verticalCenter

                    visible: deviceRow.current
                    text: "󰄬"
                    color: Style.accent
                    font.pixelSize: Style.iconSize
                }

                Text {
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: Style.s(14)
                    anchors.right: checkIcon.left
                    anchors.rightMargin: Style.s(10)
                    anchors.verticalCenter: parent.verticalCenter

                    text: Sound.deviceLabel(deviceRow.modelData, page.devices)
                    color: deviceRow.current ? Style.accent : "white"
                    font.pixelSize: Style.compact ? 13 : 14
                    font.bold: deviceRow.current
                    elide: Text.ElideRight
                }
            }
        }
    }

    // ---- Apps ----

    Text {
        textFormat: Text.PlainText
        text: "Apps"
        color: "#aaaaaa"
        font.pixelSize: 12
    }

    Text {
        textFormat: Text.PlainText
        visible: page.streams.length === 0
        text: page.input ? "No apps are recording" : "No apps are playing"
        color: "#777777"
        font.pixelSize: 13
    }

    // Scrolls once there are more apps than fit.
    Flickable {
        visible: page.streams.length > 0
        width: parent.width
        height: Math.min(contentHeight, Style.s(340))
        contentHeight: streamColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: streamColumn

            width: parent.width
            spacing: Style.s(16)

            Repeater {
                model: page.streams

                delegate: StreamRow {
                    required property var modelData

                    width: streamColumn.width
                    stream: modelData
                    devices: page.devices
                    active: page.active
                }
            }
        }
    }
}
