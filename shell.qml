//@ pragma UseQApplication
// Without a platform theme Qt only knows the bare hicolor icon theme, so
// icons that apps ask for by name (tray items such as Solaar's
// "battery-low", launcher entries) were missing. Same theme as GTK/qt6ct.
//@ pragma IconTheme breeze-dark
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
