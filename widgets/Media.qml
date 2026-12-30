pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import "utils"
import "../services"

// Desktop: what's playing (any MPRIS player: Spotify, browsers, mpd, …).
// The bar shows the track of the current player and hides itself when
// nothing has a track; middle-click plays or pauses. The popup has the cover,
// a seek bar, the usual controls, the player's volume, and a chip per player
// when there are several.
BarPopupButton {
    id: root

    readonly property string iconFont: "NotoSans Nerd Font Propo"

    // Players with something to show. Browsers register one per tab that
    // ever played media, most of them empty; playerctld mirrors another
    // player; and Electron/CEF apps (Spotify) register twice, once under
    // their own name and once as chromium.instanceN, so the same app and
    // track is kept once, preferring the app's own name.
    readonly property var players: {
        const result = []
        const seen = new Map()
        const candidates = Mpris.players.values
            .filter(player => player.trackTitle.length > 0 && !player.dbusName.includes("playerctld"))
            .sort((a, b) => a.dbusName.includes("chromium.instance") - b.dbusName.includes("chromium.instance"))
        for (const player of candidates) {
            const key = player.identity + "\n" + player.trackTitle
            if (seen.has(key))
                continue
            seen.set(key, true)
            result.push(player)
        }
        return result
    }

    // The one picked in the popup, while it's still there.
    property string chosenName: ""

    // The picked player, else one that's playing, else the last one that was.
    readonly property var player: {
        const list = players
        return list.find(p => p.dbusName === chosenName)
               ?? list.find(p => p.isPlaying)
               ?? list.find(p => p.dbusName === lastPlaying)
               ?? list[0]
               ?? null
    }

    property string lastPlaying: ""

    Instantiator {
        model: Mpris.players

        delegate: Connections {
            required property var modelData
            target: modelData

            function onIsPlayingChanged() {
                if (modelData.isPlaying) {
                    root.lastPlaying = modelData.dbusName
                    // A player that starts playing takes over the bar.
                    root.chosenName = ""
                }
            }
        }
    }

    visible: player !== null
    implicitWidth: visible ? barRow.implicitWidth + 2 * Host.buttonPadding : 0
    implicitHeight: Host.barHeight

    function glyph(codepoint) {
        return String.fromCodePoint(codepoint)
    }

    // "3:07", "1:02:45"
    function formatTime(seconds) {
        if (!(seconds >= 0))
            return "–:––"
        const s = Math.floor(seconds % 60)
        const m = Math.floor(seconds / 60) % 60
        const h = Math.floor(seconds / 3600)
        const pad = n => String(n).padStart(2, "0")
        return h > 0 ? h + ":" + pad(m) + ":" + pad(s) : m + ":" + pad(s)
    }

    function artistOf(player) {
        return player ? player.trackArtist : ""
    }

    // MPRIS doesn't announce position changes while playing; ask while the
    // popup is showing them.
    Timer {
        interval: 1000
        repeat: true
        running: root.popupVisible && root.player !== null && root.player.isPlaying
        onTriggered: root.player.positionChanged()
    }

    onPopupVisibleChanged: {
        if (popupVisible && player)
            player.positionChanged()
    }

    Row {
        id: barRow

        anchors.centerIn: parent
        spacing: 8

        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            text: root.glyph(root.player && root.player.isPlaying ? 0xF03E4 : 0xF040A)   // pause / play
            color: "white"
            font.pixelSize: 16
            font.family: root.iconFont
        }

        Text {
            textFormat: Text.PlainText
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, 280)
            text: root.player ? root.player.trackTitle
                                + (root.artistOf(root.player) ? "  ·  " + root.artistOf(root.player) : "") : ""
            color: root.player && root.player.isPlaying ? "white" : "#888888"
            font.pixelSize: 13
            elide: Text.ElideRight
        }
    }

    // Middle-click: play / pause, without opening the popup.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.MiddleButton
        onClicked: {
            if (root.player && root.player.canTogglePlaying)
                root.player.togglePlaying()
        }
    }

    popup: Rectangle {
        implicitWidth: Style.w(420)
        implicitHeight: content.implicitHeight + 2 * Style.s(18)
        color: "transparent"

        ColumnLayout {
            id: content

            readonly property var player: root.player

            x: Style.s(18)
            y: Style.s(18)
            width: parent.width - 2 * Style.s(18)
            spacing: Style.s(14)

            // One chip per player, when there's a choice.
            Flow {
                Layout.fillWidth: true
                visible: root.players.length > 1
                spacing: Style.s(8)

                Repeater {
                    model: root.players

                    delegate: Chip {
                        required property var modelData

                        text: (modelData.isPlaying ? root.glyph(0xF040A) + "  " : "") + modelData.identity
                        selected: content.player === modelData
                        onClicked: root.chosenName = modelData.dbusName
                    }
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Style.s(14)

                // Cover, or a note when there's none.
                Rectangle {
                    Layout.preferredWidth: Style.s(96)
                    Layout.preferredHeight: Style.s(96)
                    radius: Style.radius
                    color: "#1c1c1c"
                    clip: true

                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        visible: cover.status !== Image.Ready
                        text: root.glyph(0xF075A)   // music-note
                        color: "#555555"
                        font.pixelSize: Style.f(36)
                        font.family: root.iconFont
                    }

                    Image {
                        id: cover

                        anchors.fill: parent
                        source: content.player ? content.player.trackArtUrl : ""
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        sourceSize.width: 192
                        sourceSize.height: 192
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 3

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: content.player ? content.player.trackTitle : ""
                        color: "white"
                        font.pixelSize: Style.f(16)
                        font.bold: true
                        wrapMode: Text.Wrap
                        maximumLineCount: 2
                        elide: Text.ElideRight
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: root.artistOf(content.player)
                        color: "#dddddd"
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        visible: text.length > 0
                        text: content.player ? content.player.trackAlbum : ""
                        color: "#aaaaaa"
                        font.pixelSize: 12
                        elide: Text.ElideRight
                    }

                    Text {
                        textFormat: Text.PlainText
                        Layout.fillWidth: true
                        text: content.player ? content.player.identity : ""
                        color: "#777777"
                        font.pixelSize: 11
                        elide: Text.ElideRight
                    }
                }
            }

            // Seek bar: click or drag anywhere on it.
            ColumnLayout {
                Layout.fillWidth: true
                visible: content.player !== null && content.player.lengthSupported && content.player.length > 0
                spacing: 4

                Item {
                    id: seekBar

                    readonly property real length: content.player ? content.player.length : 0
                    // While dragging, follow the pointer rather than the player.
                    property real dragFraction: -1
                    readonly property real fraction: dragFraction >= 0 ? dragFraction
                                                     : length > 0 && content.player
                                                       ? Math.min(1, content.player.position / length) : 0

                    Layout.fillWidth: true
                    implicitHeight: Style.s(20)

                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        height: seekMouse.containsMouse || seekMouse.pressed ? 8 : 6
                        radius: height / 2
                        color: "#404040"

                        Rectangle {
                            width: Math.max(parent.height, parent.width * seekBar.fraction)
                            height: parent.height
                            radius: height / 2
                            color: seekMouse.pressed ? "#99ccff" : "#80bfff"
                        }
                    }

                    MouseArea {
                        id: seekMouse

                        anchors.fill: parent
                        hoverEnabled: true
                        enabled: content.player !== null && content.player.canSeek
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor

                        function fractionAt(x) {
                            return Math.max(0, Math.min(1, x / width))
                        }

                        onPressed: (mouse) => seekBar.dragFraction = fractionAt(mouse.x)
                        onPositionChanged: (mouse) => {
                            if (pressed)
                                seekBar.dragFraction = fractionAt(mouse.x)
                        }
                        onReleased: (mouse) => {
                            content.player.position = fractionAt(mouse.x) * seekBar.length
                            seekBar.dragFraction = -1
                        }
                    }
                }

                RowLayout {
                    Layout.fillWidth: true

                    Text {
                        textFormat: Text.PlainText
                        text: root.formatTime(seekBar.fraction * seekBar.length)
                        color: "#aaaaaa"
                        font.pixelSize: 11
                        font.features: { "tnum": 1 }
                    }

                    Item { Layout.fillWidth: true }

                    Text {
                        textFormat: Text.PlainText
                        text: root.formatTime(seekBar.length)
                        color: "#aaaaaa"
                        font.pixelSize: 11
                        font.features: { "tnum": 1 }
                    }
                }
            }

            // Shuffle, previous, play/pause, next, loop.
            RowLayout {
                Layout.alignment: Qt.AlignHCenter
                spacing: Style.s(10)

                IconButton {
                    visible: content.player !== null && content.player.shuffleSupported
                    text: root.glyph(content.player && content.player.shuffle ? 0xF049D : 0xF049E)   // shuffle / shuffle-disabled
                    textSize: Style.f(18)
                    opacity: content.player && content.player.shuffle ? 1 : 0.5
                    onClicked: content.player.shuffle = !content.player.shuffle
                }

                IconButton {
                    enabled: content.player !== null && content.player.canGoPrevious
                    text: root.glyph(0xF04AE)   // skip-previous
                    textSize: Style.f(24)
                    onClicked: content.player.previous()
                }

                // The big one.
                Rectangle {
                    implicitWidth: Style.s(56)
                    implicitHeight: Style.s(56)
                    radius: Style.s(28)
                    opacity: enabled ? 1 : 0.4
                    enabled: content.player !== null && content.player.canTogglePlaying
                    color: playMouse.pressed ? "#99ccff" : "#80bfff"

                    Text {
                        textFormat: Text.PlainText
                        anchors.centerIn: parent
                        text: root.glyph(content.player && content.player.isPlaying ? 0xF03E4 : 0xF040A)
                        color: "#202020"
                        font.pixelSize: Style.f(28)
                        font.family: root.iconFont
                    }

                    ClickArea {
                        id: playMouse
                        anchors.fill: parent
                        onClicked: content.player.togglePlaying()
                    }
                }

                IconButton {
                    enabled: content.player !== null && content.player.canGoNext
                    text: root.glyph(0xF04AD)   // skip-next
                    textSize: Style.f(24)
                    onClicked: content.player.next()
                }

                IconButton {
                    visible: content.player !== null && content.player.loopSupported
                    text: root.glyph(content.player && content.player.loopState === MprisLoopState.Track
                                     ? 0xF0458 : 0xF0456)   // repeat-once / repeat
                    textSize: Style.f(18)
                    opacity: content.player && content.player.loopState !== MprisLoopState.None ? 1 : 0.5
                    // None → Playlist → Track → None, like most players.
                    onClicked: {
                        const state = content.player.loopState
                        content.player.loopState = state === MprisLoopState.None ? MprisLoopState.Playlist
                                                 : state === MprisLoopState.Playlist ? MprisLoopState.Track
                                                 : MprisLoopState.None
                    }
                }
            }

            FillSlider {
                Layout.fillWidth: true
                visible: content.player !== null && content.player.volumeSupported
                from: 0
                to: 1
                value: content.player ? content.player.volume : 0
                icon: root.glyph(0xF057E)   // volume-high
                label: Math.round(value * 100) + "%"
                onMoved: content.player.volume = value
            }

            ActionButton {
                Layout.fillWidth: true
                visible: content.player !== null && content.player.canRaise
                text: "Show " + (content.player ? content.player.identity : "")
                onClicked: {
                    content.player.raise()
                    root.popupVisible = false
                }
            }
        }
    }
}
