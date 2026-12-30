# corium documentation

Notes for whoever has to change this bar next (most likely me, having forgotten
everything). The [top-level README](../README.md) says what the bar is and how to
run it; these pages explain how it works.

## Where to start

| If you want to… | Read |
| --- | --- |
| Understand how the pieces fit together | [architecture.md](architecture.md) |
| Change or fix something in a specific bar item | [bar-widgets.md](bar-widgets.md) |
| Change how state is read from the system (timers, stats, launcher, …) | [services.md](services.md) |
| Touch the notebook launcher, thumbnails, templates or the open-notebook tabs | [notebooks.md](notebooks.md) |
| Touch Wi-Fi (especially eduroam / 802.1X), Bluetooth, VPNs or airplane mode | [connectivity.md](connectivity.md) |
| Touch the calendar or the `corium-calendar` C++ helper | [calendar.md](calendar.md) |
| Know which programs, files and config outside this repo it depends on | [system-integration.md](system-integration.md) |
| Run, debug, add a widget, or check the known rough edges | [development.md](development.md) |

## The 30-second version

- It's a [Quickshell](https://quickshell.org) config. Quickshell runs QML and
  hot-reloads it when files change. Entry point: [`shell.qml`](../shell.qml),
  which creates [`widgets/TabletBar.qml`](../widgets/TabletBar.qml) or
  [`widgets/DesktopBar.qml`](../widgets/DesktopBar.qml) (picked by
  [`services/Host.qml`](../services/Host.qml)) once per screen.
- The bar is a row of **widgets** (`widgets/`). Most of them are a
  `BarPopupButton`: an icon in the bar that opens a black "organic" popup
  hanging off the bar's bottom edge.
- Anything that holds state or talks to the system for more than one widget
  lives in a **service** singleton (`services/`).
- Almost all system access is done by **running command-line tools** (`busctl`,
  `gdbus`, `brightnessctl`, `systemctl`, …) through Quickshell's
  `Process`, plus a few native Quickshell integrations (PipeWire, UPower,
  system tray, Hyprland, Bluetooth, MPRIS).
- The one thing QML couldn't do is read KOrganizer's calendar, so that is a
  small C++/Qt program in `helpers/calendar/` that the clock talks to over
  stdin/stdout in JSON lines.
- It's built for one touchscreen laptop (big touch targets, and it leans on
  rules in the Hyprland config, `~/.config/hypr/hyprland.lua`, for the
  notebook workspaces) and one desktop PC, which gets a slimmer bar, a
  read-only PDF and Markdown browser over `~/Notes` and a window list instead of the
  notebook tabs. What differs between them is in `services/Host.qml`.

## Repo map

```
shell.qml                     entry point; loads TabletBar or DesktopBar
widgets/
  TabletBar.qml               the tablet's bar: one PanelWindow per screen, lays out everything
  DesktopBar.qml              the desktop's bar
  NotebookLauncher.qml        notebooks popup (uses widgets/notebooks/); PDF and notes browser on the desktop
  AppLauncher.qml             application launcher popup
  Workspaces.qml              a range of workspaces (1–5 on the tablet, the monitor's 10 on the desktop)
  OpenNotebooks.qml           tabs for open Xournal++ windows (doc:* workspaces), tablet
  WindowList.qml              tabs for the windows on the monitor's workspace, desktop
  Media.qml                   what's playing (MPRIS), desktop
  Email.qml                   Thunderbird scratchpad toggle with unread badge, desktop
  Notifications.qml           dunst notification history and do-not-disturb
  NetworkStatus.qml           network details, throughput and VPNs, desktop
  Temperatures.qml            CPU / GPU / drive temperatures, desktop
  ScreenshotTool.qml          runs `screenshot`
  OnScreenKeyboardToggle.qml  toggles wvkbd
  Connectivity.qml            Wi-Fi + Bluetooth (+ VPN) icons; popup with quick toggles and three tabs
  Brightness.qml              brightness popup (brightnessctl)
  Audio.qml                   volume icon and mic indicator; popup with Output and Input tabs (PipeWire)
  Battery.qml                 battery + power profile popup (UPower)
  SysMonitor.qml              CPU/mem/swap meters, graphs, processes, services
  SysTray.qml                 StatusNotifier tray (one button + popup)
  Clock.qml                   clock; popup with calendar, timers, stopwatch
  Time.qml                    singleton: the "HH : MM" string shown in the bar
  audio/                      device pages, app stream rows, level meters and the volume OSD of the audio popup
  connectivity/               Wi-Fi, Bluetooth and VPN pages (with the Tailscale card), and the bar's Tailscale icon
  notebooks/                  notebook browser components
  sysmon/                     system monitor pages and the graph
  timers/                     timers and stopwatch pages of the clock popup
  utils/                      shared building blocks: BarPopupButton, OrganicPopUp, PopupCloser, BarSeparator, FillSlider, ClickArea,
                              ActionButton, Chip, IconButton, Toggle, InputField,
                              PasswordField, TabSwitcher
services/
  qmldir                      registers the singletons below
  Host.qml                    which machine this is, and what differs (bar height, notebook root, …)
  CalendarEvents.qml          talks to the corium-calendar helper
  Iwd.qml                     Wi-Fi via iwd's D-Bus API
  Rfkill.qml                  radio kill switches and airplane mode
  Vpn.qml                     VPN profiles; connects through the corium-vpn helper
  Tailscale.qml               Tailscale state, exit node and devices, via the tailscale CLI
  LauncherState.qml           launcher favourites / recents (persisted)
  Timers.qml                  countdown timers (persisted)
  Stopwatch.qml               stopwatch (persisted)
  SystemStats.qml             CPU / memory / swap sampling
  Network.qml                 network interfaces, addresses and throughput (desktop)
  Sensors.qml                 hwmon and nvidia-smi temperatures (desktop)
  Thunderbird.qml             Thunderbird running/shown state and unread count (desktop)
  Style.qml                   popup sizes and hover per machine (touch on the tablet, compact on the desktop)
  VoiceEffects.qml            voice effects for calls, through EasyEffects' local server
  Sound.qml                   audio devices, app streams and whether a mic is in use (PipeWire)
  Dunst.qml                   dunst's notification history, via dunstctl
  Notebooks.qml               browse, search, recents, create volumes, thumbnails, page counts
  Xournalpp.qml               opening volumes in Xournal++ and tracking its windows (tablet)
helpers/                      native helpers: corium-calendar (CMake project), corium-vpn (root script)
docs/                         you are here
```
