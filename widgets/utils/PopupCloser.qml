import QtQuick
import Quickshell
import "../../services"

// Goes over a bar. Popups don't cover the bar, so this closes the open one
// on any press there. The press is passed on to whatever is underneath
// (another popup button then opens its own popup), except on the open
// popup's own button, where it's swallowed so the button doesn't reopen it.
// Presses on the items in `ignored` leave the popup open.
MouseArea {
    id: closer

    required property var barWindow
    property var ignored: []

    anchors.fill: parent
    z: 1
    acceptedButtons: Qt.AllButtons

    onPressed: (mouse) => {
        mouse.accepted = false
        const open = PopupState.current
        if (!open)
            return
        for (const item of ignored) {
            if (item && item.contains(item.mapFromItem(closer, mouse.x, mouse.y)))
                return
        }
        if (open.QsWindow.window === barWindow
                && open.contains(open.mapFromItem(closer, mouse.x, mouse.y)))
            mouse.accepted = true
        PopupState.current = null
    }
}
