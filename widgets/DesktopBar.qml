import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import "../services"
import "utils"

// The bar on the desktop: no touch, brightness, battery, on-screen keyboard
// or Xournal++ tabs. The middle shows the windows on the monitor's workspace;
// NetworkStatus and Temperatures are desktop-only widgets.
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

                Media {
                    Layout.fillHeight: true
                }

                RowLayout {
                    NetworkStatus {
                        Layout.fillHeight: true
                    }
                    Audio {
                        Layout.fillHeight: true
                    }
                    // Together, so the thermometer reads as part of the
                    // system monitor.
                    RowLayout {
                        Layout.fillHeight: true
                        spacing: 0

                        SysMonitor {
                            Layout.fillHeight: true
                            screen: bar.screen
                        }
                        Temperatures {
                            Layout.fillHeight: true
                        }
                    }
                }

                SysTray {
                    Layout.fillHeight: true
                    panelWindow: bar
                }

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

            PopupCloser {
                barWindow: bar
            }
        }
    }
}
