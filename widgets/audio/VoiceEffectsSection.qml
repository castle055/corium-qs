import QtQuick
import QtQuick.Controls
import "../utils"
import "../../services"

// The Input page's voice effects: a tile per effect to turn it on, and for
// the ones that are on, a slider for their one setting. Applied by
// EasyEffects (see VoiceEffects); hidden if it isn't installed.
Column {
    id: section

    // Whether the page is on screen: reads EasyEffects' state when it shows.
    property bool active: false

    visible: VoiceEffects.installed
    spacing: Style.s(10)

    onActiveChanged: {
        if (active)
            VoiceEffects.refresh()
    }

    // The slider rows' name column fits the longest effect name.
    TextMetrics {
        id: nameMetrics

        font.pixelSize: 12
        text: VoiceEffects.definitions.filter(d => d.slider).map(d => d.label)
                  .reduce((a, b) => b.length > a.length ? b : a, "")
    }

    readonly property var known: VoiceEffects.definitions.map(d => VoiceEffects.chainName(d))
    // Plugins in the current chain that setting up would remove.
    readonly property var replaced: VoiceEffects.currentChain.filter(p => !known.includes(p))

    // ---- Header ----

    Item {
        width: parent.width
        height: Math.max(heading.implicitHeight, allOff.implicitHeight)

        Text {
            id: heading
            textFormat: Text.PlainText

            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "Voice effects" + (VoiceEffects.activeCount > 0 ? " · " + VoiceEffects.activeCount + " on" : "")
            color: "#aaaaaa"
            font.pixelSize: 12
        }

        Text {
            id: allOff
            textFormat: Text.PlainText

            visible: VoiceEffects.ready && VoiceEffects.activeCount > 0
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            text: "Turn all off"
            color: allOffMouse.containsMouse ? "white" : Style.accent
            font.pixelSize: 12

            ClickArea {
                id: allOffMouse

                anchors.fill: parent
                // About 40 px to tap on the tablet.
                anchors.margins: Style.compact ? -6 : -14
                tint: false
                onClicked: VoiceEffects.allOff()
            }
        }
    }

    // ---- Not available yet ----

    Text {
        textFormat: Text.PlainText
        visible: !VoiceEffects.running
        width: parent.width
        text: "Voice effects run in Easy Effects, which isn't running."
        color: "#777777"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    ActionButton {
        visible: !VoiceEffects.running
        text: "Start Easy Effects"
        onClicked: VoiceEffects.start()
    }

    // Already set up, but EasyEffects came back without the effects (it
    // restarted without saving): VoiceEffects reloads them.
    Text {
        textFormat: Text.PlainText
        visible: VoiceEffects.running && !VoiceEffects.ready && VoiceEffects.restoring
        width: parent.width
        text: "Restoring voice effects in Easy Effects…"
        color: "#aaaaaa"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    Text {
        textFormat: Text.PlainText
        visible: VoiceEffects.running && !VoiceEffects.ready && !VoiceEffects.restoring
        width: parent.width
        text: VoiceEffects.otherPreset && VoiceEffects.wasSetUp
              ? "Easy Effects has another microphone preset loaded. Setting up loads the voice effects again, with the ones that were on."
              : "Setting up adds pitch, echo, reverb, underwater, radio and noise removal to Easy Effects' microphone chain, all off."
              + (section.replaced.length > 0
                 ? " It replaces what's in the chain now: " + section.replaced.map(p => p.replace(/#\d+$/, "")).join(", ") + "."
                 : "")
        color: "#aaaaaa"
        font.pixelSize: 12
        wrapMode: Text.Wrap
    }

    ActionButton {
        visible: VoiceEffects.running && !VoiceEffects.ready && !VoiceEffects.restoring
        primary: true
        text: VoiceEffects.settingUp ? "Setting up…" : "Set up voice effects"
        enabled: !VoiceEffects.settingUp
        onClicked: VoiceEffects.setUp()
    }

    Text {
        textFormat: Text.PlainText
        visible: VoiceEffects.error !== ""
        width: parent.width
        text: VoiceEffects.error
        color: "#ff7777"
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    // ---- Effects ----

    Grid {
        id: tiles

        visible: VoiceEffects.ready
        width: parent.width
        columns: 3
        spacing: Style.s(8)

        readonly property real tileWidth: (width - (columns - 1) * spacing) / columns

        Repeater {
            model: VoiceEffects.definitions

            delegate: Rectangle {
                id: tile

                required property var modelData
                readonly property bool on: VoiceEffects.isOn(modelData.id)
                // Its plugin package isn't installed: shown dimmed, can't be turned on.
                readonly property string needs: VoiceEffects.missingPackage(modelData.id)

                width: tiles.tileWidth
                height: Style.s(56)
                radius: Style.radius
                color: on ? (tileMouse.pressed ? Style.accentPressed : Style.accent)
                          : (tileMouse.pressed ? "#353535" : "#1c1c1c")
                opacity: needs !== "" && !on ? 0.35 : 1

                Behavior on color {
                    ColorAnimation { duration: 120 }
                }

                Column {
                    anchors.centerIn: parent
                    spacing: Style.s(3)

                    Text {
                        textFormat: Text.PlainText
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.icon
                        color: tile.on ? "#202020" : "white"
                        font.pixelSize: Style.iconSize
                        font.family: "NotoSans Nerd Font Propo"
                    }

                    Text {
                        textFormat: Text.PlainText
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: tile.modelData.label
                        color: tile.on ? "#202020" : "#cccccc"
                        font.pixelSize: 12
                        font.bold: tile.on
                    }
                }

                ClickArea {
                    id: tileMouse

                    anchors.fill: parent
                    // Still lets an effect that's on be turned off.
                    enabled: tile.needs === "" || tile.on
                    onClicked: VoiceEffects.setOn(tile.modelData.id, !tile.on)
                }
            }
        }
    }

    // Which effects can't work here, and what to install.
    Text {
        textFormat: Text.PlainText
        readonly property var missing: {
            const byPackage = {}
            for (const def of VoiceEffects.definitions) {
                const pkg = VoiceEffects.missingPackage(def.id)
                if (pkg !== "")
                    (byPackage[pkg] = byPackage[pkg] || []).push(def.label)
            }
            return Object.keys(byPackage).map(pkg => byPackage[pkg].join(", ") + " need" + (byPackage[pkg].length === 1 ? "s " : " ") + pkg)
        }

        visible: VoiceEffects.ready && missing.length > 0
        width: parent.width
        text: missing.join("; ") + ". Install " + (missing.length === 1 ? "it" : "them") + ", then restart Easy Effects."
        color: "#ffaa00"
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }

    // A slider for each effect that has a setting, shown while it's on. The
    // model mustn't depend on the effects' state: it changes with every
    // value, and a recomputed model rebuilds the sliders, ending a drag.
    Repeater {
        model: VoiceEffects.definitions.filter(d => d.slider)

        delegate: Row {
            id: sliderRow

            required property var modelData

            visible: VoiceEffects.ready && VoiceEffects.isOn(modelData.id)
            width: section.width
            spacing: Style.s(10)

            Text {
                id: name
                textFormat: Text.PlainText

                width: Math.ceil(nameMetrics.advanceWidth) + 2
                anchors.verticalCenter: parent.verticalCenter
                text: sliderRow.modelData.label
                color: "#cccccc"
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            FillSlider {
                width: parent.width - name.width - parent.spacing
                implicitHeight: Style.sliderHeight
                anchors.verticalCenter: parent.verticalCenter

                from: sliderRow.modelData.slider.from
                to: sliderRow.modelData.slider.to
                stepSize: sliderRow.modelData.slider.step
                snapMode: Slider.SnapAlways
                value: VoiceEffects.valueOf(sliderRow.modelData.id)
                label: sliderRow.modelData.slider.format(value)
                widestLabel: {
                    const s = sliderRow.modelData.slider
                    const a = s.format(s.from), b = s.format(s.to)
                    return a.length >= b.length ? a : b
                }
                // Pitch: mark no change.
                marker: sliderRow.modelData.id === "pitch" ? 0 : NaN

                onMoved: VoiceEffects.setValue(sliderRow.modelData.id, value)
            }
        }
    }

    // Effects apply to what apps record; the monitor plays the same thing.
    Text {
        textFormat: Text.PlainText
        visible: VoiceEffects.ready && VoiceEffects.activeCount > 0 && !Sound.monitoring
        width: parent.width
        text: "Turn on monitoring (󰋋 above) to hear yourself with the effects."
        color: "#777777"
        font.pixelSize: 11
        wrapMode: Text.Wrap
    }
}
