import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../services"
import "utils"

// The bar on the desktop: no touch, brightness, battery, on-screen keyboard
// or Xournal++ tabs. The middle shows the windows on the monitor's workspace;
// NetworkStatus and Temperatures are desktop-only widgets. The right side
// is in groups split by thin lines.
Scope {
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData

            anchors {
                top: true
                left: true
                right: true
            }

            implicitHeight: Host.barHeight

            Rectangle {
                anchors.fill: parent
                color: "black"
            }

            RowLayout {
                anchors.fill: parent
                spacing: 10

                RowLayout {
                    Layout.fillHeight: true
                    spacing: 0

                    // PDFs under ~/Notes, opened in the default viewer.
                    NotebookLauncher {
                        Layout.fillHeight: true
                        screen: bar.screen
                    }

                    AppLauncher {
                        screen: bar.screen
                    }
                }

                Workspaces {
                    Layout.fillHeight: true
                    firstId: Host.firstWorkspace(bar.screen.name)
                    count: Host.workspaceCount
                    cellWidth: 28
                }

                WindowList {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                    screen: bar.screen
                }

                // The right side, in groups split by thin lines: what's
                // playing | the tray | controls | health | attention and
                // the time. No spacing inside a group; every button has
                // Host.buttonPadding either side.
                RowLayout {
                    Layout.fillHeight: true
                    spacing: 0

                    Media {
                        id: media

                        Layout.fillHeight: true
                    }

                    BarSeparator {
                        visible: media.visible
                    }

                    // The tray's icons have no padding of their own. Not
                    // hidden when empty (a hidden Row stops laying out its
                    // icons, so it would never come back); it's just 0 wide.
                    SysTray {
                        id: tray

                        readonly property bool empty: implicitWidth === 0

                        Layout.fillHeight: true
                        Layout.leftMargin: empty ? 0 : Host.buttonPadding
                        Layout.rightMargin: empty ? 0 : Host.buttonPadding
                        panelWindow: bar
                    }

                    BarSeparator {
                        visible: !tray.empty
                    }

                    Audio {
                        Layout.fillHeight: true
                    }
                    NetworkStatus {
                        Layout.fillHeight: true
                    }

                    BarSeparator {}

                    // The thermometer reads as part of the system monitor.
                    SysMonitor {
                        Layout.fillHeight: true
                        screen: bar.screen
                    }
                    Temperatures {
                        Layout.fillHeight: true
                    }

                    BarSeparator {}

                    Email {
                        Layout.fillHeight: true
                    }
                    Notifications {
                        Layout.fillHeight: true
                        screen: bar.screen
                    }
                    Clock {
                        Layout.fillHeight: true
                    }
                }
            }

            PopupCloser {
                barWindow: bar
            }
        }
    }
}
