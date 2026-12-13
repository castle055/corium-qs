pragma Singleton

import QtQuick
import Quickshell

/**
 * Which bar popup is open. Only one can be open at a time, across every bar:
 * opening a BarPopupButton makes it `current` and closes the previous one.
 */
Singleton {
    // The BarPopupButton whose popup is open, or null.
    property Item current: null
}
