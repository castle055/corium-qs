import QtQuick
import "../../services"

// The bar's Tailscale indicator (Connectivity on the tablet, NetworkStatus on
// the desktop): the same lan glyph as the VPN tab's Tailscale card, shown
// only while Tailscale is up or going up or down, so it takes no room
// otherwise. Grey and pulsing while it changes.
Text {
    id: root
    textFormat: Text.PlainText

    readonly property bool changing: Tailscale.pending === "up" || Tailscale.pending === "down"
                                     || Tailscale.backendState === "Starting"

    visible: Tailscale.running || root.changing
    text: String.fromCodePoint(0xF0317)   // lan
    color: Tailscale.running && !root.changing ? "white" : "#aaaaaa"
    font.pixelSize: 16

    SequentialAnimation on opacity {
        running: root.changing
        loops: Animation.Infinite
        alwaysRunToEnd: true

        NumberAnimation { to: 0.3; duration: 500 }
        NumberAnimation { to: 1; duration: 500 }
    }
}
