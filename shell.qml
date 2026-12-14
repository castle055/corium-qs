//@ pragma UseQApplication
import Quickshell
import QtQuick
import "widgets" as Widgets
import "services"

// One bar layout per machine; see services/Host.qml.
Scope {
    Loader {
        active: Host.tablet
        sourceComponent: Widgets.TabletBar {}
    }

    Loader {
        active: Host.desktop
        sourceComponent: Widgets.DesktopBar {}
    }
}
