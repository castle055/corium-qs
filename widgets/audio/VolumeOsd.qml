import QtQuick
import Quickshell
import Quickshell.Wayland
import "../../services"

// A short-lived pill just under the bar's Audio button showing the volume, or
// whether the microphone is muted, after it changes from outside the popup
// (media keys, scrolling on the bar button). Takes no input.
PanelWindow {
    id: osd

    // Shown for this long after the last change.
    property int timeout: 1500

    // What changed: "output" or "input".
    property string kind: "output"

    // Where to centre it: the Audio button's centre, in screen x.
    property real anchorX: 0

    function show(newKind, x) {
        kind = newKind
        anchorX = x
        shown = true
        hideTimer.restart()
    }

    property bool shown: false

    readonly property var node: kind === "input" ? Sound.source : Sound.sink
    readonly property bool hasAudio: !!(node && node.audio)
    readonly property bool muted: hasAudio && node.audio.muted
    readonly property real volume: hasAudio ? node.audio.volume : 0

    visible: shown || pill.opacity > 0

    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "corium-osd"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    exclusionMode: ExclusionMode.Ignore

    anchors.top: true
    anchors.left: true
    // The bar doesn't reserve space for overlays, so clear it by hand.
    margins.top: Host.barHeight + 8
    // Under the button, kept on screen.
    margins.left: {
        const screenWidth = screen ? screen.width : 0
        return Math.max(8, Math.min(screenWidth - implicitWidth - 8, anchorX - implicitWidth / 2))
    }

    implicitWidth: 300
    implicitHeight: 56
    color: "transparent"

    // Clicks go through to whatever is underneath.
    mask: Region {}

    Timer {
        id: hideTimer

        interval: osd.timeout
        onTriggered: osd.shown = false
    }

    Rectangle {
        id: pill

        anchors.fill: parent
        radius: height / 2
        color: "#101010"
        border.color: "#333333"
        border.width: 1

        opacity: osd.shown ? 1 : 0

        Behavior on opacity {
            NumberAnimation { duration: 150 }
        }

        Text {
            id: icon
            textFormat: Text.PlainText

            anchors.left: parent.left
            anchors.leftMargin: 20
            anchors.verticalCenter: parent.verticalCenter

            text: osd.kind === "input" ? Sound.micIcon(osd.muted) : Sound.volumeIcon(osd.volume, osd.muted)
            color: osd.muted ? "#ff7777" : "white"
            font.pixelSize: 22
        }

        // The microphone shows only whether it's muted.
        Text {
            textFormat: Text.PlainText
            visible: osd.kind === "input"
            anchors.left: icon.right
            anchors.leftMargin: 14
            anchors.verticalCenter: parent.verticalCenter

            text: osd.muted ? "Microphone muted" : "Microphone on"
            color: "white"
            font.pixelSize: 14
        }

        Item {
            visible: osd.kind === "output"
            anchors.left: icon.right
            anchors.leftMargin: 14
            anchors.right: percent.left
            anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            height: 8

            Rectangle {
                anchors.fill: parent
                radius: height / 2
                color: "#404040"
            }

            // Past 100% the bar fills up and turns amber.
            Rectangle {
                width: Math.max(height, Math.min(1, osd.volume) * parent.width)
                height: parent.height
                radius: height / 2
                color: osd.muted ? "#666666" : osd.volume > 1.001 ? "#ffcc66" : "#80bfff"

                Behavior on width {
                    NumberAnimation { duration: 80 }
                }
            }
        }

        Text {
            id: percent
            textFormat: Text.PlainText

            visible: osd.kind === "output"
            anchors.right: parent.right
            anchors.rightMargin: 20
            anchors.verticalCenter: parent.verticalCenter
            width: 38
            horizontalAlignment: Text.AlignRight

            text: osd.hasAudio ? Math.round(osd.volume * 100) + "%" : "--"
            color: osd.muted ? "#aaaaaa" : "white"
            font.pixelSize: 13
        }
    }
}
