import QtQuick
import "../../services"

// A MouseArea for anything clickable in a popup. On the desktop (Style.hover)
// it shows a pointing-hand cursor and lays a faint highlight over its parent
// while the pointer is on it, so every button and row reacts to hover the
// same way whatever its own colours are. On the tablet it's a plain
// MouseArea.
MouseArea {
    id: area

    // Draw the highlight; off for hit areas bigger than what they belong to
    // (a glyph with negative margins), where it would show as a box.
    property bool tint: true

    hoverEnabled: Style.hover
    cursorShape: enabled ? Style.cursor : Qt.ArrowCursor

    Rectangle {
        anchors.fill: parent
        visible: area.tint && Style.hover
        radius: area.parent && area.parent.radius !== undefined ? area.parent.radius : 0
        color: "white"
        opacity: area.containsMouse && !area.pressed && area.enabled ? 0.06 : 0

        Behavior on opacity {
            NumberAnimation { duration: 90 }
        }
    }
}
