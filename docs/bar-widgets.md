# Bar widgets

One section per bar item. The order is set in
[`widgets/TabletBar.qml`](../widgets/TabletBar.qml) and
[`widgets/DesktopBar.qml`](../widgets/DesktopBar.qml). Both start with the
notebook and app launchers and the workspaces; then the tablet has the
open-notebook tabs and the desktop the [window list](#window-list-desktop). The desktop's right side
is in groups split by thin lines
([`utils/BarSeparator.qml`](../widgets/utils/BarSeparator.qml): 1 × 14 px,
`#333`, 4 px margin either side), with no spacing inside a group: media | audio, network |
system monitor, thermometer | email, notifications, clock, tray. The tablet's is
grouped the same way, with taller lines (20 px) for its 48 px bar:
screenshot, keyboard | connectivity, brightness, audio | battery,
system monitor | notifications, clock, tray. The tray button, last on both, is
hidden while there are no tray items; the separator after Media is hidden while
nothing plays. Every button on
the right has `Host.buttonPadding` either side of its content (6 px on the
desktop, 12 on the tablet), so the gaps
are set by that alone; on the tablet the icon buttons stay square and Brightness and
Battery stay 60 px wide for touch, and Audio at least 60 px (wider while the
microphone indicator shows). The desktop's launchers on
the left keep 12 px. For the
`BarPopupButton` / `OrganicPopUp` mechanics they share, see
[architecture.md](architecture.md#the-popup-pattern).

---

## Notebook launcher

[`widgets/NotebookLauncher.qml`](../widgets/NotebookLauncher.qml) — a
`BarPopupButton` (left side, full height, 450 px wide, 680 while reading a
note, `keyboardFocus: true`)
whose popup is a `NotebookManager` rooted at `Host.documentsRoot`
(`~/Notes/Notebooks` on the tablet, `~/Notes` on the desktop, where it's a
read-only browser for PDFs and Markdown notes; see [notebooks.md](notebooks.md#on-the-desktop)).

- Opening the popup refreshes the Recent strip and, on the desktop, which
  folders have PDFs in them (`manager.refresh()`).
- Closing it resets the manager: closes any editor page and leaves search.
- It closes itself when `Notebooks.volumeShown` fires, i.e. once the window
  of a volume you opened is on screen (or you were switched to it), or on
  the desktop right after launching the viewer. Otherwise its backdrop would
  sit over the page and swallow the first tap.

All the logic is in `widgets/notebooks/` and `services/Notebooks.qml`; see
[notebooks.md](notebooks.md).

To change the folder, edit `documentsRoot` in `services/Host.qml`.


---

## Window list (desktop)

[`widgets/WindowList.qml`](../widgets/WindowList.qml) — takes the place of the
open-notebook tabs on the desktop. One tab per window on the active workspace
of the bar's monitor (`Hyprland.monitorFor(screen).activeWorkspace.toplevels`,
leaving out windows without a title),
with the app's icon (looked up through `DesktopEntries.heuristicLookup` on
the Wayland app id) and its title. The focused window's tab is highlighted.
Click to focus (`hl.dsp.focus({window = "address:0x…"})`), middle-click to
close. Tabs share the width like browser tabs (90–260 px); a cut-off title
shows in full on hover.


---

## Media (desktop)

[`widgets/Media.qml`](../widgets/Media.qml) — MPRIS players
(`Quickshell.Services.Mpris`): Spotify, browsers, mpd, … The bar shows a
play/pause glyph and "title · artist" (at most 280 px) of the current player,
(grey while paused), and hides itself when no player has a track.
Middle-click plays or pauses.

- **Which player**: the one picked in the popup; else one that's playing;
  else the last one that was playing. A player that starts playing takes
  over again.
- **Which players are listed**: those with a track title. `playerctld` is
  skipped (it mirrors another player), and the same app and track is listed
  once: Electron/CEF apps such as Spotify register both under their own name
  and as `chromium.instanceN`.
- **Popup**: a chip per player when there are several, the cover
  (`trackArtUrl`), title, artist, album and player name, a seek bar (click or
  drag; only when the player reports a length), shuffle / previous /
  play-pause / next / repeat (None → Playlist → Track), the player's own
  volume, and "Show <player>" (`raise()`).
- MPRIS doesn't announce position changes during playback, so a 1 s timer
  calls `positionChanged()` while the popup is open and something is playing.
---

## Network status (desktop)

[`widgets/NetworkStatus.qml`](../widgets/NetworkStatus.qml) — replaces
Connectivity on the desktop, which is wired only and has its links managed by
dhcpcd. The bar shows a globe, crossed out and grey when there's no
connection, and the VPN shield while a VPN is connected or connecting, or a
Tailscale exit node is in use, and a network glyph while Tailscale is on
(grey and pulsing while it turns on or off). The
popup has two tabs. **Network** is read-only, from the
[`Network`](services.md#network) service: a card per interface (state, link speed, IPv4/IPv6, gateway and DNS for the one the
default route uses, MAC, traffic since boot; values are selectable for
copying) and a throughput graph of that interface, scaled to the largest rate
in the last ten minutes. **VPN** is the same `VpnPage` as on the tablet (see
[connectivity.md](connectivity.md)); it needs the `corium-vpn` helper
installed (`helpers/README.md`) and says so until it is.

---

## Temperatures (desktop)

[`widgets/Temperatures.qml`](../widgets/Temperatures.qml) — a bare CPU
thermometer ([`sysmon/Thermometer.qml`](../widgets/sysmon/Thermometer.qml): a
glass thermometer: a 4 px tube on an 8 px bulb with a 1 px grey edge and a 2
px column of liquid inside, 18 px tall like the system monitor's meters), with
no icon, centred in its button (`Host.buttonPadding` each side) placed with no spacing
just right of the system monitor so it reads as part of it. It's empty at 30
°C and full at 95 °C, blue, amber from 80 °C and red from 90 °C. The GPU isn't
in the bar, to keep it uncluttered; it's only in the popup. Without a CPU
reading the bar shows a grey thermometer icon. The exact values are in the
popup. The popup has CPU and GPU graphs (the GPU card adds load, power and
fan; GPU memory is graphed in the system monitor) and every other sensor (drives with their limit, amber
within 5 °C of it; network chip, …), from the [`Sensors`](services.md#sensors) service. If there's no CPU
sensor it says how to load `k10temp`.
---

## App launcher

[`widgets/AppLauncher.qml`](../widgets/AppLauncher.qml) — left-side, full-height,
800 px popup with `keyboardFocus: true`.

- **Data:** Quickshell's `DesktopEntries`. Three `ScriptModel`s:
  favourites and recents (IDs from `LauncherState`, mapped through
  `DesktopEntries.byId`, unknown IDs dropped) and the filtered list of all
  apps.
- **Search:** case-insensitive substring match on name, generic name and
  comment. Apps with `Terminal=true` are always hidden. Sorted by name.
  While the search field has text, only "Results" is shown (favourites and
  recents are hidden). The field is cleared whenever the popup closes, and
  the list scrolls back to the top on every keystroke.
- **Launching:** `LauncherState.launchApplication(app)`, which records it in
  recents (max 12) and calls `app.execute()`.
- **Favourites:** the star on each tile in "All Applications" toggles
  `LauncherState.toggleFavorite`.
- Grid: 5 columns for favourites/recents (48 px icons), 6 for the full list
  (30 px icons). The three grids repeat the same delegate; change all three if
  you change one.

Launching an app also closes the popup (`root.popupVisible = false`).

The commented-out block at the bottom of the file is left over from an older
full-screen launcher (`LauncherWindow.qml`, since deleted).

---

## Workspaces

[`widgets/Workspaces.qml`](../widgets/Workspaces.qml) — always shows
workspaces `firstId` … `firstId + count - 1`, whether they exist or not:
**1–5** on the tablet, and on the desktop the 10 of the bar's monitor
(`Host.firstWorkspace(screen.name)`: 1–10 on HDMI-A-1, 11–20 on DP-1, as
the Hyprland workspace rules assign them). They're labelled 1 … `count`
whatever their ids, so DP-1's 11–20 also show as 1–10. Looks each one up in
`Hyprland.workspaces` to know if it's focused (grey background) or occupied
(lighter number).

Clicking dispatches `hl.dsp.focus({ workspace = N })`; the mouse wheel moves
through the open workspaces (`e+1` / `e-1`). That string is
Hyprland's Lua-config dispatcher syntax (this machine runs Hyprland with
`hyprland.lua`); if Hyprland's dispatch syntax changes, update it here and in
`OpenNotebooks.qml`.

---

## Open notebooks

[`widgets/OpenNotebooks.qml`](../widgets/OpenNotebooks.qml) — one tab per
Hyprland workspace whose name starts with `doc:`. Each Xournal++ window gets
its own such workspace thanks to a rule in the **Hyprland config**, not in this
repo (see [notebooks.md](notebooks.md#open-notebook-tabs)).

- Label: the title of the first window in the workspace without
  ` - Xournal++` and the extension (so `Lecture3.xopp - Xournal++` →
  `Lecture3`). Long names are elided with `…`.
- Width: browser-style. Tabs are up to `maxTabWidth` (180) wide and share
  the space evenly, shrinking to `minTabWidth` (72) when many are open.
- Hover: if the label is elided, the full name pops up below the tab after
  500 ms (a `PopupWindow` anchored to the tab).
- Tap: `workspace.activate()`.
- ✕ button: if that workspace is focused, first go back to
  `previous_per_monitor`; then close the window by address.

---

## Screenshot

[`widgets/ScreenshotTool.qml`](../widgets/ScreenshotTool.qml) — runs
`screenshot` (a personal script on `PATH`, `~/.local/bin/scripts/screenshot`,
not in this repo).

## On-screen keyboard

[`widgets/OnScreenKeyboardToggle.qml`](../widgets/OnScreenKeyboardToggle.qml) —
sends `SIGRTMIN` to `wvkbd-deskintl` (`pkill -RTMIN`), which makes wvkbd toggle
its visibility. It does **not** start wvkbd; something else must have it
running. The `keyboardVisible` property just flips locally and isn't used for
anything visible.

---

## Connectivity

[`widgets/Connectivity.qml`](../widgets/Connectivity.qml) plus
[`widgets/connectivity/`](../widgets/connectivity). Wi-Fi and Bluetooth icons
in the bar (an airplane in airplane mode), plus a shield while a VPN is up and a
network glyph while Tailscale is on;
the popup has quick toggles and Wi-Fi / Bluetooth / VPN tabs. Big enough to have its own page:
[connectivity.md](connectivity.md).

---

## Brightness

[`widgets/Brightness.qml`](../widgets/Brightness.qml) — everything through
`brightnessctl`.

- Reads `brightnessctl max` once and `brightnessctl get` every 2 s (and after
  every change). Polls are ignored while the slider is being dragged so it
  doesn't jump back.
- Popup: one `FillSlider`, 1–100 %. Changes are rate-limited to one
  `brightnessctl set N%` every 40 ms.
- Mouse wheel on the bar icon: ±10 %, snapped to multiples of 10, with an
  accumulator so a single smooth-scroll gesture doesn't overshoot.
- All `set` calls pass `--min-value=5` so the screen can't go fully black.

This widget overrides `BarPopupButton`'s click handling with its own
`MouseArea` (to catch wheel events), which also opens the popup.

---

## Audio

[`widgets/Audio.qml`](../widgets/Audio.qml) — Quickshell's PipeWire integration.

Devices, app streams and the helpers below come from the
[`Sound`](services.md#sound) service; the pages are in
[`widgets/audio/`](../widgets/audio).

- Bar: an icon for the volume level (no percentage), grey while muted.
  Scrolling changes the volume in 5% steps, stopping at 100% like the media
  keys; middle-click mutes. While an app is recording from a microphone a
  mic appears beside it, red while live and amber while muted; clicking it
  mutes or unmutes the microphone.
- Popup: Output and Input tabs (`TabSwitcher`; "Input · in use" while an app
  records). Each is a `DevicePage`: mute button (same height as the slider),
  volume `FillSlider` (0–150% with a mark at 100%, snapping to it within 3%;
  dimmed while muted but still works), the device list (tap to make it the
  default via `Pipewire.preferredDefaultAudioSink` / `…Source`), and the apps
  playing or recording (`StreamRow`: icon, name, title, volume, mute, and a
  chip with the app's device that opens a list to move it). The apps list
  scrolls past 340 px.
- Input page only: **voice effects** (`VoiceEffectsSection`, from the
  [`VoiceEffects`](services.md#voiceeffects) service): a 3×2 grid of tiles
  (Pitch, Echo, Reverb, Underwater, Radio, Denoise) to turn each on, and a slider
  under the grid for each one that's on and has a setting (pitch −12…+12
  semitones with a tick at 0, echo 50–600 ms, reverb and underwater 0–100%).
  The slider rows are built once (one per effect with a setting) and only
  shown or hidden: a model that depended on the effects' state was rebuilt
  with every value change, which ended a drag after its first step.
  "Turn all off" in the header. Turning an effect off resets its slider.
  The bar saves which effects are on and puts them back whenever it
  connects to EasyEffects (bar restarts, EasyEffects restarting or
  crashing, reboots), since EasyEffects only saves on a clean exit; see
  [services.md](services.md#voiceeffects). They're applied by EasyEffects, so they reach
  every app that records the microphone (calls); the section is hidden
  without EasyEffects, offers to start it when it isn't running, and offers a
  one-time "Set up" (listing what it would replace) when its input chain
  lacks the plugins. While any is on and the monitor is off, a line points to
  the monitor to hear them.
- Input page only: a headphones button after the slider turns on the
  microphone monitor (`Sound.monitoring`): the microphone plays through the
  default output, so you hear yourself. With EasyEffects it plays
  EasyEffects' source, which is what apps record, so the voice effects are
  heard too. Accent-filled while on,
  with an amber line under the row suggesting headphones (speakers feed
  back). Its playback side shows on the Output page's apps as "Microphone
  monitor", for its own volume and mute. It stays on until turned off, and
  stops when the shell exits or reloads.
- Level meters (`LevelMeter`): under the device slider on both pages, and a
  thinner one under each app's slider. Mono app streams are measured by
  `helpers/peak/corium-peak` instead of Quickshell's monitor, which can't
  handle them (see below). Each runs a `PwNodePeakMonitor` (a
  small capture stream) only while its page is on screen, and samples it on
  `Sound`'s shared 20 Hz clock in whole percent; green, amber past 60%, red
  past 90%. Measured on the desktop with the Output page open (device +
  Spotify meters): corium ~2% CPU, versus ~0.45% with the popup closed, which
  is the same as before the meters. Unsynchronised per-peak updates with a
  smoothing animation had cost ~4%.
- **Mono app streams.** Quickshell 0.3.2's `PwNodePeakMonitor` captures in
  stereo and, for streams, divides each channel by the stream's matching
  channel volume; a mono stream has no front left/right, so it drops every
  reading and logs "is missing channels present in capture stream" for each
  buffer (thousands of lines during a call). For an app stream without both
  front channels, `LevelMeter` disables that monitor and runs
  [`helpers/peak/corium-peak`](../helpers/peak/corium-peak) (Python): it
  records the stream with `pw-record --raw` as mono float at 24 kHz and
  prints the largest sample of each 50 ms window; the meter applies the same
  cube root and inverse stream volume as Quickshell. One run per meter
  (a `Process` per run, restarted after 1 s if `pw-record` stops), under
  `setpriv --pdeathsig`; its node (`corium-peak`) is one of `Sound.ours()`.
  ~0.2% CPU and ~9 MB per mono meter while shown. Devices aren't affected
  (no volume division), so mono microphones use Quickshell's monitor.
- On-screen display (`VolumeOsd`): a pill just under the Audio button
  (centred on it, kept on screen) with the volume, or "Microphone muted/on", for 1.5 s after the default
  sink's volume or mute, or the default source's mute, changes from outside
  the popup (media keys, scrolling). Every bar has an Audio button; only the
  one on Hyprland's focused monitor shows it. Changes in the first 800 ms
  after the default device changes (or at startup) are ignored, since those
  are PipeWire reporting the new device's volume.

---

## Battery

[`widgets/Battery.qml`](../widgets/Battery.qml) — `UPower.displayDevice` and
`PowerProfiles`.

- Low: ≤ 20 % and not charging (amber). Critical: ≤ 10 % and not charging
  (red). The button is 60 px wide.
- Popup: percentage, time to full / time to empty (and an estimate of the
  total runtime, `timeToEmpty * 100 / percentage`), a level bar, and three
  power-profile buttons (Power saver / Balanced / Performance; Performance is
  hidden if the machine doesn't offer it).
- Power profiles need **power-profiles-daemon** running.
- Guarded with `battery.ready` because UPower's display device is briefly
  unready at startup.

---

## System monitor

[`widgets/SysMonitor.qml`](../widgets/SysMonitor.qml) plus
[`widgets/sysmon/`](../widgets/sysmon). Data from
[`services/SystemStats.qml`](services.md#systemstats).

**Bar:** icon plus three tiny vertical meters: CPU (blue), memory (green), swap
(purple). Each turns amber at ≥ 80 % and red at ≥ 95 % (`levelColor`).

**Popup** (right side, full height, 560 px, keyboard focus for the filter fields):

1. Disk space: one thin [`sysmon/FilesystemRow.qml`](../widgets/sysmon/FilesystemRow.qml)
   per filesystem (mount point, 6 px bar in grey until `levelColor` turns it
   amber/red, used / size · available), no card and no history.
2. Full-width `GraphCard`s stacked so their time axes line up: CPU,
   memory + swap overlaid, and on the desktop GPU memory (teal, used / total,
   from [`Sensors`](services.md#sensors); only with an NVIDIA GPU, in a
   `Loader` gated on `Host.desktop` so the tablet never creates `Sensors`).
   Drawn by
   [`sysmon/Graph.qml`](../widgets/sysmon/Graph.qml), a `Canvas` that plots
   0–100 series with the newest sample on the right; the x axis always spans
   `SystemStats.historyLength` samples (10 minutes).
3. Tabs (`TabSwitcher`): Processes / Services.

### Processes page

[`widgets/sysmon/ProcessesPage.qml`](../widgets/sysmon/ProcessesPage.qml)

- One command per refresh:
  `ps -eo pid=,user:32=; echo ===; cat /proc/[0-9]*/stat`. `ps` is only used
  for user names; everything else is parsed from `/proc/<pid>/stat`.
- CPU % = Δ(utime + stime) / 100 ticks/s / elapsed seconds / cores, so it
  needs two samples. On opening it takes a second one after 500 ms. Clock
  ticks (100) and page size (4096) are hardcoded.
- Memory = RSS pages × 4096.
- Kernel threads (pid 2 and its children) are hidden.
- Columns: name (user underneath), PID, CPU, memory. Tapping a column header
  sorts by it (name and PID ascending first, CPU and memory descending); tap
  the active one again to reverse. Filter matches name substring, exact PID,
  or exact user.
- The `ListModel` is updated in place (`set`/`append`/`remove`) so the scroll
  position survives refreshes.
- Tapping a row expands it: shows the full command line
  (`/proc/<pid>/cmdline`) and **End (SIGTERM)** / **Kill (SIGKILL)** buttons
  (`kill -s TERM|KILL -- pid`). While a row is expanded the list stops
  refreshing so rows don't move under your finger.
- Refreshes every `SystemStats.interval` (2 s) while visible, unless being
  scrolled.

### Services page

[`widgets/sysmon/ServicesPage.qml`](../widgets/sysmon/ServicesPage.qml)

- Scope: **User** or **System** services. System services are read-only
  (rows can't be expanded).
- Listing: `systemctl --user|--system list-units --type=service --all
  --output=json` merged with `list-unit-files --output=json`, so installed but
  never-loaded services also appear. Template units (`foo@.service`) and
  aliases are dropped.
- For user scope, services whose unit file is directly in
  `~/.config/systemd/user/` (or instances of a template there) are grouped
  first as **My services**; everything else is "Other services".
- Within each group: failed, then running/transitioning, then stopped, then
  by name. Status filter chips: All / Running / Failed (with a failed count).
- Expanded user-service row: **Start / Stop / Restart** (`systemctl --user
  <verb> -- unit`) and **Logs**, which shows the last 300 lines of
  `journalctl --user-unit=<unit>` with a Refresh button.
- Refreshes every 5 s while visible and the log view is closed.

---

## System tray

[`widgets/SysTray.qml`](../widgets/SysTray.qml) — the tray folded into one
`BarPopupButton` at the right end of the bar, after the clock (so its popup
opens at the screen's right edge). The bar shows a chevron, blue while any item
has `Status.NeedsAttention`; the button is hidden while `SystemTray.items` is
empty.

- The popup lists the items, one `Style.rowHeight` row each: icon and title
  (`title`, else `tooltipTitle`, else `id`; blue when the item needs
  attention). Clicking a row calls `activate()` and closes the popup, or opens
  the menu for `onlyMenu` items. Right click, a long press, or the row's ⋮
  button (for touch) opens the item's menu.
- Menus are drawn inside the popup with `QsMenuOpener`, not as native menus:
  a back row with the item's (or submenu's) title, then the entries, with
  separators, disabled entries dimmed, check box / radio states and entry
  icons. Entries with children open in place (`menuStack`); others call
  `triggered()` and close the popup. DBus access-key underscores are
  stripped. Closing the popup, or the item going away, returns to the list.



---

## Email (desktop)

[`widgets/Email.qml`](../widgets/Email.qml) — Thunderbird, replacing the
waybar `custom/email` module and working the same way, from the
[`Thunderbird`](services.md#thunderbird) service. A Hyprland window rule
(`hyprland.lua`) puts Thunderbird on the `special:email` workspace, so it
lives in a scratchpad.

- **Click**: if Thunderbird is running, show or hide the scratchpad
  (`hl.dsp.workspace.toggle_special("email")`); otherwise start
  `/usr/bin/thunderbird`. (The keybinding in `kb/main.lua` does the same.)
- **Look** (waybar's three classes): while the scratchpad is showing
  (`special-active`) the button gets the dark `#222222` background an open
  popup button has; the envelope is white while Thunderbird runs
  (`special-inactive`) and grey when it doesn't (`special-closed`). It's
  filled while there's unread mail. It's first in the group with notifications
  and the clock.
- **Badge**: unread messages in all inboxes, as Thunderbird last wrote them
  to its folder summaries.
---

## Notifications

[`widgets/Notifications.qml`](../widgets/Notifications.qml) — on both
bars, just left of the clock (after Email on the desktop): dunst's notification history, from the [`Dunst`](services.md#dunst) service. dunst
itself still shows the notifications; its config
(`~/.config/dunst/dunstrc`) is styled like the bar: black cards with 12 px
corners and a `#262626` border, Noto Sans, the app name small and grey, the
summary bold, the body `#aaaaaa`, `#80bfff` progress bars, red for critical,
top-right 10 px under the bar.

- **Bar**: a bell; filled with a blue badge
  counting notifications that reached the history since the popup was last
  opened, outlined when there are none, crossed out and grey while
  do-not-disturb is on. Hidden if dunst isn't answering.
- **Popup**: a do-not-disturb switch (`dunstctl set-paused`; while on it says
  how many are waiting), the history newest first, and "Clear all". Each
  card has the icon dunst used (or the app's from the theme), app name, age,
  summary and body (markup stripped); critical ones have a red border.
  Clicking a card brings up the app that sent it (its most recent window,
  or its desktop entry if it has none; see
  [services.md](services.md#dunst)) and removes it from the history; ×
  only removes it (`history-rm`). Grows with the list up to
  two thirds of the screen, then scrolls.
- Only closed or expired notifications are in dunst's history, so one that's
  still on screen isn't listed (or counted) yet.
---

## Clock

[`widgets/Clock.qml`](../widgets/Clock.qml) plus
[`widgets/timers/`](../widgets/timers). Keyboard focus is on (for the timer
name field).

**Bar:** `Time.time` (from [`widgets/Time.qml`](../widgets/Time.qml), which runs
`date +"%H : %M"` every second). When any timer exists, a timer icon appears
before the time (dimmed if all are paused). The whole thing fades to amber
while a running timer is close to finishing (`Timers.almostDone`).

**Popup:** current date/time header, then three tabs. The selected tab
(`page`) is remembered between openings.

### Calendar tab

- Each time the popup opens it jumps to today (`goToToday`).
- Month grid uses Qt Quick Controls' `MonthGrid`, `DayOfWeekRow` and
  `WeekNumberColumn`, with `locale: Qt.locale("en_GB")` so weeks start on
  Monday while names stay English (the system locale is en_US).
- Navigation: arrow buttons, horizontal swipe (> 40 px), or mouse wheel.
  Tapping a greyed day from the neighbouring month switches to that month and
  keeps it selected.
- Events: fetched from `CalendarEvents.fetch(from, to, cb)` for the shown
  month ±14 days (the grid shows parts of neighbouring months). Results are
  grouped into `eventsByDay` keyed by `YYYY-MM-DD`. A `requestToken` drops
  stale answers if the month changed before the reply arrived. It refetches
  when the service emits `updated` while the popup is open.
- Each day shows up to three dots in the event's calendar colour (fallback
  `#80bfff`). The selected day's events are listed below (scrolls after four),
  with "All day", "09:30 – 10:15", or "…" for a side that falls on another
  day.
- The events section is hidden entirely if the helper isn't running
  (`CalendarEvents.ready` false); the calendar grid still works.
- A sync button next to "Today" calls `CalendarEvents.sync()`, which syncs
  every Akonadi resource holding calendars (Google, CalDAV, …). Its icon spins
  while `CalendarEvents.syncing`; resources that couldn't sync (not configured,
  offline) are listed above it in amber. New events arrive through the usual
  `updated` refetch.

Full calendar pipeline: [calendar.md](calendar.md).

### Timers tab

[`widgets/timers/TimersPage.qml`](../widgets/timers/TimersPage.qml) — UI for
[`services/Timers.qml`](services.md#timers).

- Running timers as cards: remaining time, label (or "5 min" etc.), progress
  bar, **+1 min**, a bell to turn the sound on/off at any time (highlighted
  when on), pause/resume and cancel. Amber when within the warning
  threshold.
- New timer: h / min / s fields with up/down buttons that wrap around and
  auto-repeat while held (`HoldButton`: first step on press, then every 90 ms
  after 400 ms), presets (1, 3, 5, 10, 15, 30, 45 min, 1 h), optional name (Enter
  starts it), and a "play a sound" toggle.

### Stopwatch tab

[`widgets/timers/StopwatchPage.qml`](../widgets/timers/StopwatchPage.qml) — UI
for [`services/Stopwatch.qml`](services.md#stopwatch). Big time display with
centiseconds, current lap time, Lap/Reset and Start/Pause/Resume buttons, and
a list of laps newest-first with the fastest in green and slowest in red (when
there are ≥ 2). Redraws every 10 ms only while running *and* visible.
