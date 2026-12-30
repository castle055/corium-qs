import QtQuick
import Quickshell.Widgets
import "../utils"
import "../../services"

// One app playing or recording: its icon, name and what it's playing, a
// volume slider with a mute button, its live level, and the device it uses. Tapping the
// device opens a list to move the app to another one.
Column {
    id: row

    required property var stream
    // The devices it can move to: Sound.sinks or Sound.sources.
    property var devices: []
    // Whether it's on screen; the level meter only runs then.
    property bool active: false

    property bool picking: false

    readonly property bool hasAudio: !!(stream && stream.audio)
    readonly property bool muted: hasAudio && stream.audio.muted
    readonly property var device: Sound.deviceOf(stream)

    spacing: Style.s(6)

    Item {
        width: parent.width
        // Tall enough for the device chip, which is a touch target on the tablet.
        height: Style.compact ? Style.s(32) : 40

        IconImage {
            id: appIcon

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            implicitSize: Style.s(24)
            source: Sound.appIcon(row.stream)
            opacity: row.device ? 1 : 0.5
        }

        Column {
            anchors.left: appIcon.right
            anchors.leftMargin: 10
            anchors.right: deviceChip.left
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter

            Text {
                textFormat: Text.PlainText
                width: parent.width
                text: Sound.appName(row.stream)
                color: "white"
                font.pixelSize: 13
                font.bold: true
                elide: Text.ElideRight
            }

            Text {
                textFormat: Text.PlainText
                width: parent.width
                visible: text !== ""
                text: Sound.streamTitle(row.stream)
                color: "#aaaaaa"
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        // The device the app uses; tap to pick another.
        Rectangle {
            id: deviceChip

            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Style.w(150), chipText.implicitWidth + Style.s(24))
            height: Style.compact ? Style.s(28) : 40
            radius: height / 2
            color: chipMouse.pressed || row.picking ? "#404040"
                 : chipMouse.containsMouse ? Style.hoverLight : "#262626"

            Text {
                id: chipText
                textFormat: Text.PlainText

                anchors.fill: parent
                anchors.leftMargin: Style.s(12)
                anchors.rightMargin: Style.s(12)
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter

                text: (row.device
                       ? Sound.deviceLabel(row.device, row.devices)
                       : row.stream.isSink ? "Not playing" : "Not recording") + "  " + (row.picking ? "󰅃" : "󰅀")
                color: row.device ? "white" : "#aaaaaa"
                font.pixelSize: 11
                elide: Text.ElideMiddle
            }

            MouseArea {
                id: chipMouse

                anchors.fill: parent
                hoverEnabled: Style.hover
                cursorShape: Style.cursor
                onClicked: row.picking = !row.picking
            }
        }
    }

    Row {
        width: parent.width
        spacing: Style.s(8)

        Rectangle {
            id: muteButton

            width: Style.compact ? 24 : slider.height
            height: width
            radius: height / 2
            color: muteMouse.pressed ? "#505050"
                 : row.muted ? (muteMouse.containsMouse ? "#5a2e2e" : "#4a2626")
                 : muteMouse.containsMouse ? Style.hoverLight : "#333333"

            Text {
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: row.stream.isSink
                      ? Sound.volumeIcon(row.hasAudio ? row.stream.audio.volume : 0, row.muted)
                      : Sound.micIcon(row.muted)
                color: row.muted ? "#ff7777" : "white"
                font.pixelSize: Style.s(15)
            }

            MouseArea {
                id: muteMouse

                anchors.fill: parent
                hoverEnabled: Style.hover
                cursorShape: Style.cursor
                onClicked: {
                    if (row.hasAudio)
                        row.stream.audio.muted = !row.stream.audio.muted
                }
            }
        }

        FillSlider {
            id: slider

            width: parent.width - muteButton.width - parent.spacing
            implicitHeight: Style.compact ? Style.sliderHeight : 40
            anchors.verticalCenter: parent.verticalCenter

            from: 0
            to: 1
            opacity: row.muted ? 0.5 : 1
            value: row.hasAudio ? row.stream.audio.volume : 0
            label: row.hasAudio ? Math.round(value * 100) + "%" : "--"

            onMoved: {
                if (row.hasAudio)
                    row.stream.audio.volume = value
            }
        }
    }

    // Lined up under the slider.
    LevelMeter {
        x: slider.x
        width: slider.availableWidth
        implicitHeight: Style.compact ? 3 : 4
        node: row.stream
        active: row.active
        muted: row.muted
    }

    // Where to move the app.
    Column {
        width: parent.width
        visible: row.picking
        spacing: 2

        Text {
            textFormat: Text.PlainText
            width: parent.width
            visible: Sound.easyEffectsRouting
            bottomPadding: 4
            text: "Easy Effects moves apps back to its own " + (row.stream.isSink ? "output" : "input")
                  + " unless “Process all " + (row.stream.isSink ? "output" : "input") + "s” is off."
            color: "#ffaa00"
            font.pixelSize: 11
            wrapMode: Text.Wrap
        }

        Repeater {
            model: row.devices

            delegate: Rectangle {
                id: choice

                required property var modelData
                readonly property bool current: modelData === row.device

                width: parent.width
                height: Style.compact ? Style.s(38) : Style.rowHeight
                radius: Style.s(8)
                color: choiceMouse.pressed ? "#404040" : current ? "#262626"
                     : choiceMouse.containsMouse ? Style.hoverColor : "transparent"

                Text {
                    textFormat: Text.PlainText
                    anchors.left: parent.left
                    anchors.leftMargin: Style.s(12)
                    anchors.right: parent.right
                    anchors.rightMargin: Style.s(12)
                    anchors.verticalCenter: parent.verticalCenter

                    text: Sound.deviceLabel(choice.modelData, row.devices)
                    color: choice.current ? Style.accent : "white"
                    font.pixelSize: 13
                    font.bold: choice.current
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: choiceMouse

                    anchors.fill: parent
                    hoverEnabled: Style.hover
                    cursorShape: Style.cursor
                    onClicked: {
                        Sound.moveStream(row.stream, choice.modelData)
                        row.picking = false
                    }
                }
            }
        }
    }
}
