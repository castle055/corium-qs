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

            implicitHeight: 48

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

                RowLayout {
                    ScreenshotTool {
                    }
                    OnScreenKeyboardToggle {
                        id: oskToggle
                    }
                }

                RowLayout {
                    Connectivity {
                        Layout.fillHeight: true
                    }
                    Brightness {
                        Layout.fillHeight: true
                    }
                    Audio {
                        Layout.fillHeight: true
                    }
                    Battery {
                        Layout.fillHeight: true
                    }
                    SysMonitor {
                        Layout.fillHeight: true
                        screen: bar.screen
                    }
                }

                SysTray {
                    Layout.fillHeight: true
                    panelWindow: bar
                }

                Clock {
                    Layout.fillHeight: true
                }
            }

            // Popups don't cover the bar, so close the open one here. The press
            // is passed on to whatever is underneath (another popup button
            // then opens its own popup), except on the open popup's own
            // button, where it's swallowed so the button doesn't reopen it.
            // The keyboard toggle leaves the popup open, so the on-screen
            // keyboard can be brought up for a text field inside it.
            MouseArea {
                id: popupCloser
                anchors.fill: parent
                z: 1
                acceptedButtons: Qt.AllButtons

                onPressed: (mouse) => {
                    mouse.accepted = false
                    const open = PopupState.current
                    if (!open)
                        return
                    if (oskToggle.contains(oskToggle.mapFromItem(popupCloser, mouse.x, mouse.y)))
                        return
                    if (open.QsWindow.window === bar
                            && open.contains(open.mapFromItem(popupCloser, mouse.x, mouse.y)))
                        mouse.accepted = true
                    PopupState.current = null
                }
            }
        }
    }
  //PanelWindow {
  //    id: test_win
  //    anchors {
  //        left: true
  //    }
  //    implicitWidth: 1270/3
  //    implicitHeight: screen.height - 48
  //    color: "black"

  //    NotebookManager {
  //        basePath: Quickshell.env("HOME") + "/Notes/Notebooks"
  //        implicitWidth: test_win.implicitWidth
  //    }
  //}
}
