import Quickshell
import Quickshell.Wayland
import QtQuick
import QtQuick.Layouts
import Quickshell.Hyprland
import "../services"
import "notebooks"
import "utils"

Scope {
    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: bar
            required property var modelData
            screen: modelData

            //WlrLayershell.layer: WlrLayer.Overlay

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
                    Layout.minimumHeight: 30
                }
                OpenNotebooks {
                    Layout.fillHeight: true
                    Layout.fillWidth: true
                }
              //Clock {
              //    //anchors.centerIn: parent
              //    //Layout.minimumHeight: 30
              //    Layout.fillHeight: true
              //    Layout.fillWidth: true
              //}

                // The right side, in groups split by thin lines like the
                // desktop's: tools | the tray | controls | power and health |
                // attention and the time. No spacing inside a group; the
                // buttons stay big enough to tap.
                RowLayout {
                    Layout.fillHeight: true
                    spacing: 0

                    ScreenshotTool {
                        Layout.fillHeight: true
                    }
                    OnScreenKeyboardToggle {
                        id: oskToggle

                        Layout.fillHeight: true
                    }

                    BarSeparator {}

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

                    Connectivity {
                        Layout.fillHeight: true
                    }
                    Brightness {
                        Layout.fillHeight: true
                    }
                    Audio {
                        Layout.fillHeight: true
                    }

                    BarSeparator {}

                    Battery {
                        Layout.fillHeight: true
                    }
                    SysMonitor {
                        Layout.fillHeight: true
                        screen: bar.screen
                    }

                    BarSeparator {}

                    Notifications {
                        Layout.fillHeight: true
                        screen: bar.screen
                    }
                    Clock {
                        Layout.fillHeight: true
                    }
                }
            }

            // Closes the open popup on presses on the bar. The keyboard
            // toggle leaves it open, so the on-screen keyboard can be brought
            // up for a text field inside it.
            PopupCloser {
                barWindow: bar
                ignored: [oskToggle]
            }
        }
    }
}
