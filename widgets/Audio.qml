import QtQuick
import Quickshell
import Quickshell.Hyprland
import "utils"
import "audio"
import "../services"

// Volume, microphone, devices and per-app audio. The bar shows the volume as
// an icon (scroll to change it, middle-click to mute) and, while an app is
// recording from a microphone, a mic that mutes the microphone when clicked.
// The popup has an Output and an Input page.
BarPopupButton {
    id: root

    // On the desktop, Host.buttonPadding either side like the other bar
    // buttons; on the tablet, at least 60 px for touch.
    implicitWidth: Host.desktop
                   ? content.implicitWidth + 2 * Host.buttonPadding
                   : Math.max(60, content.implicitWidth + 2 * Host.buttonPadding)
    implicitHeight: Host.barHeight

    // Which page the popup shows: "output" or "input". Kept between openings.
    property string page: "output"

    readonly property var sink: Sound.sink
    readonly property var source: Sound.source
    readonly property bool sinkReady: !!(sink && sink.audio)
    readonly property bool sourceReady: !!(source && source.audio)

    readonly property var screen: root.QsWindow.window ? root.QsWindow.window.screen : null

    function toggleMute(node) {
        if (node && node.audio)
            node.audio.muted = !node.audio.muted
    }

    // ------------------------------------------------------------------
    // Bar icons
    // ------------------------------------------------------------------

    Row {
        id: content

        anchors.centerIn: parent
        spacing: 6

        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter

            text: root.sinkReady ? Sound.volumeIcon(root.sink.audio.volume, root.sink.audio.muted) : "󰖁"
            color: root.sinkReady && !root.sink.audio.muted ? "white" : "gray"
            font.pixelSize: 18
        }

        // Only while an app is recording from a microphone: red while it can
        // hear you, amber while the microphone is muted.
        Text {
            id: micIndicator
            textFormat: Text.PlainText

            visible: Sound.micInUse
            anchors.verticalCenter: parent.verticalCenter

            readonly property bool muted: root.sourceReady && root.source.audio.muted

            text: Sound.micIcon(muted)
            color: muted ? "#ffaa00" : "#ff5555"
            font.pixelSize: 18

            MouseArea {
                // Easier to hit than the glyph alone.
                anchors.fill: parent
                anchors.margins: -4
                onClicked: root.toggleMute(root.source)
            }
        }
    }

    // Middle-click mutes, scrolling changes the volume in 5% steps (up to
    // 100%, like the media keys). Left clicks pass through to open the popup.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton

        property real wheelAccumulator: 0

        onClicked: root.toggleMute(root.sink)

        onWheel: wheel => {
            if (!root.sinkReady)
                return
            // Reset when the direction changes.
            if (wheelAccumulator * wheel.angleDelta.y < 0)
                wheelAccumulator = 0
            wheelAccumulator += wheel.angleDelta.y

            const steps = Math.trunc(wheelAccumulator / 120)
            if (steps === 0)
                return
            wheelAccumulator -= steps * 120

            const volume = root.sink.audio.volume
            let next = Math.round((volume + steps * 0.05) * 20) / 20
            if (steps > 0)
                next = volume >= 1 ? volume : Math.min(1, next)
            root.sink.audio.volume = Math.max(0, next)
        }
    }

    // ------------------------------------------------------------------
    // On-screen display
    // ------------------------------------------------------------------

    // Every bar has an Audio button; only the one on the focused monitor shows it.
    readonly property bool osdHere: !!(screen && Hyprland.focusedMonitor
                                       && Hyprland.focusedMonitor.name === screen.name)

    VolumeOsd {
        id: osd

        screen: root.screen
    }

    // Volumes "change" when the default device does or PipeWire first reports
    // them; ignore changes for a moment after that.
    property bool osdArmed: false

    onSinkChanged: disarmOsd()
    onSourceChanged: disarmOsd()
    Component.onCompleted: disarmOsd()

    function disarmOsd() {
        osdArmed = false
        armTimer.restart()
    }

    Timer {
        id: armTimer

        interval: 800
        onTriggered: root.osdArmed = true
    }

    function showOsd(kind) {
        // The popup shows the change already.
        if (osdArmed && osdHere && !popupVisible)
            osd.show(kind, root.mapToItem(null, root.width / 2, 0).x)
    }

    Connections {
        target: root.sinkReady ? root.sink.audio : null

        function onVolumesChanged() { root.showOsd("output") }
        function onMutedChanged() { root.showOsd("output") }
    }

    Connections {
        target: root.sourceReady ? root.source.audio : null

        function onMutedChanged() { root.showOsd("input") }
    }

    // ------------------------------------------------------------------
    // Popup
    // ------------------------------------------------------------------

    popup: Rectangle {
        implicitWidth: Style.w(400)
        implicitHeight: popupColumn.implicitHeight + 2 * Style.popupPadding
        color: "transparent"

        Column {
            id: popupColumn

            x: Style.popupPadding
            y: Style.popupPadding
            width: parent.width - 2 * Style.popupPadding
            spacing: Style.sectionSpacing

            TabSwitcher {
                width: parent.width

                model: [
                    { value: "output", label: "󰕾  Output" },
                    { value: "input", label: "󰍬  Input" + (Sound.micInUse ? " · in use" : "") }
                ]
                current: root.page
                onActivated: value => root.page = value
            }

            DevicePage {
                width: parent.width
                visible: root.page === "output"
                active: root.popupVisible && visible
            }

            DevicePage {
                width: parent.width
                input: true
                visible: root.page === "input"
                active: root.popupVisible && visible
            }
        }
    }
}
