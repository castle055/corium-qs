# Services

Singletons in [`services/`](../services), registered in
[`services/qmldir`](../services/qmldir). Each section lists what the service
exposes and how it gets its data. The two large ones have their own pages:
[Iwd, Rfkill, Vpn and Tailscale → connectivity.md](connectivity.md), [CalendarEvents → calendar.md](calendar.md).

| Service | Used by | Persists to |
| --- | --- | --- |
| [`LauncherState`](#launcherstate) | AppLauncher | `launcher.json` |
| [`Host`](#host) | shell.qml, bars, popups, notebook components | — |
| [`Style`](#style) | shared controls and every popup | — |
| [`Notebooks`](#notebooks) | notebook components, NotebookLauncher | `notebooks.json` (recent volumes) |
| [`Xournalpp`](#xournalpp) | Notebooks (tablet only) | — |
| [`Iwd`](#iwd) | Connectivity (WifiPage) | — (iwd's own storage) |
| [`Rfkill`](#rfkill) | Connectivity, BluetoothPage | `airplane.json` |
| [`Vpn`](#vpn) | Connectivity and NetworkStatus (VpnPage) | `vpn.json` (profiles, last used) |
| [`Tailscale`](#tailscale) | VpnPage (TailscaleSection), TailscaleIndicator in Connectivity and NetworkStatus | — (tailscaled's own state) |
| [`CalendarEvents`](#calendarevents) | Clock | — |
| [`Timers`](#timers) | Clock, TimersPage | `timers.json` |
| [`Stopwatch`](#stopwatch) | StopwatchPage | `stopwatch.json` |
| [`SystemStats`](#systemstats) | SysMonitor, ProcessesPage (`formatBytes` also in NetworkStatus, Temperatures) | — |
| [`Network`](#network) | NetworkStatus (desktop) | — |
| [`Sensors`](#sensors) | Temperatures (desktop) | — |
| [`Thunderbird`](#thunderbird) | Email (desktop) | — |
| [`VoiceEffects`](#voiceeffects) | VoiceEffectsSection (Audio's Input page), DevicePage | — (EasyEffects' own settings) |
| [`Sound`](#sound) | Audio, DevicePage, StreamRow, VolumeOsd | — |
| [`Dunst`](#dunst) | Notifications | — (dunst's own history) |
| [`PopupState`](#popupstate) | BarPopupButton, PopupCloser | — |

State files live in `~/.local/state/quickshell/by-shell/<hash>/`. Deleting one
resets that feature.

---

## LauncherState

[`services/LauncherState.qml`](../services/LauncherState.qml)

```
favorites: list<string>          desktop entry IDs
recents:   list<string>          desktop entry IDs, most recent first, max 12
isFavorite(app) / toggleFavorite(app)
launchApplication(app)           moves app to the front of recents, then app.execute()
```

Backed by a `FileView` + `JsonAdapter` that writes on every change. Creates the
file if it doesn't exist.

---

## Host

[`services/Host.qml`](../services/Host.qml) — what differs between the
machines. The machine is picked by `/etc/hostname` (`desktopHosts`), or by
`$CORIUM_HOST` (`desktop` or `tablet`) if it's set; an unknown machine is the
tablet.

```
kind / desktop / tablet        which machine this is
barHeight                      34 on the desktop, 48 on the tablet
workspaceCount                 workspaces per bar: 10 / 5
firstWorkspace(screenName)     11 for DP-1 on the desktop, else 1
documentsRoot                  ~/Notes on the desktop, ~/Notes/Notebooks on the tablet
documentExtensions             ["pdf", "md"] / ["xopp", "pdf"]
documentsReadOnly              desktop: no creating, editing, moving or trashing
documentsAnywhere              desktop: documents in plain folders too; folders without any hidden
noteTerminal                   kitty: where Markdown notes are edited (with nvim)
```

`shell.qml` loads `TabletBar` or `DesktopBar` from `kind`.

---

## Notebooks

[`services/Notebooks.qml`](../services/Notebooks.qml) — everything that touches
notebook files: browsing, search, recents, thumbnails, page counts and file
management. Opening goes through `open()`, which uses Xournal++ on the tablet
and `xdg-open` (the default PDF viewer) on the desktop. Details of the
notebook model are in [notebooks.md](notebooks.md).

```
open(file)                                         record as recent; notes: noteRequested; tablet: Xournalpp.open, desktop: xdg-open
openFiles / opening                                Xournalpp's on the tablet, always {} on the desktop
isOpen(path) / hasOpenInside(dir)
volumeShown(path)          signal                  tablet: its window appeared; desktop: right after launching
openTimedOut(path)         signal                  tablet: no window within Xournalpp.openTimeout
isDocument(fileName)                               has one of Host.documentExtensions
documentNameFilters                                the same as FolderListModel nameFilters
describeDocuments(fileNames)                       "7 volumes" (tablet), "3 PDFs · 12 notes" (desktop)
noteRequested(path)        signal                  open() was given a Markdown note: the browser previews it
isNote(name) / isImage(name)
editNote(path)                                     nvim in a floating Host.noteTerminal; emits volumeShown
noteSummary(text)                                  { heading, excerpt } for rows and card thumbnails
noteToBlocks(text)                                 [{ kind: "markdown", text } | { kind: "image", name }] for the preview
listImages(base, cb)                               cb({ lowercased file name: path }) for embeds
findNote(base, name, from, cb)                     cb(path or "") of the note an Obsidian link names
searchNotes(base, terms, cb)                       cb([{ path, line }]) notes containing every term
renderMermaid(source, cb)                          cb(pngPath, "") or cb("", reason; "missing" without mmdc), cached
recents / recentVolumes                            opened paths, newest first / first 8 existing [{ path, modified }]
refreshRecents()                                   drop missing recents, reread their mtimes
createNewVolume(notebookDir, fileName, template, cb)   copy a template there (no overwrite), open it; cb(error or "")
lookupTemplate(notebookDir, template, cb)          resolve a template name to a .xopp path, "" if none
getPageCount(path, cb)                             cb(n) or cb(-1)
generateThumbnail(path, mTime, cb)                 cb(pngPath, "") once it exists, cb("", reason) if it can't be made
listTemplates(dirs, cb)                            cb(["College/Theory", …]) found in those folders
parseVolumeName(fileName)                          { number, title, extension }
volumeFileName(number, title, extension)           the reverse ("_" for spaces)
nextVolumeNumber(fileNames) / formatVolumeNumber(n)   highest number + 1 / "03", "100"
naturalCompare(a, b)                               sort comparator: case ignored, digit runs as numbers
relativeTime(date)                                 "just now", "3 h ago", "yesterday", "12 Oct" (follows `now`)
nameError(name)                                    why it's not a valid file name, or ""
move(from, to, cb) / copy(from, to, cb)            cb(error or ""); never overwrite
trash(path, cb)                                    gio trash
showInFileManager(path)                            xdg-open
createFolder(path, cb)
createNotebook(path, metadata, cb)                 folder + notebook.json, moved into place in one go
writeMetadata(notebookDir, metadata, cb)           rewrite notebook.json in place
listDirectories(base, cb)                          cb({ folders, notebooks }) of paths under base
listContentDirs(base, cb)                          documentsAnywhere: cb(Set of dirs with a document at any depth); else cb(null)
buildIndex(base, cb)                               cb({ folders, notebooks, volumes }) for search
folderSummary(dir, contentDirs, cb)                cb({ notebooks, folders, documents: [file names] }) directly inside
listVolumes(dir, cb) / fileInfo(path, cb)          document file names / { size, modified }
pdfTitle(path, cb)                                 the title stored in a PDF, or ""
thumbnailDir    ~/.cache/quickshell/corium/notebook-thumbnails/
templateDir     ~/.local/share/quickshell/corium/notebook-templates/
```

Implementation notes:

- Everything is async via its own `run(command, cb)` / `run_script(script,
  args, cb)` (creates a `Process` per call, see
  [architecture.md](architecture.md#running-commands)). Each one is
  parented to the service and destroys itself when its process exits.
  **Don't create them with a `null` parent**: the JS garbage collector then
  destroys them mid-run and the callback never fires, which used to make
  thumbnails and page counts go missing at random.
- **Page count**: `.xopp` files are gzipped XML, so
  `gzip -dc | xmllint --xpath 'count(/xournal/page)'`; PDFs use `pdfinfo`.
- **Thumbnails**: file name is `<md5(path)>_<mtime as YYYYMMDD_HHMMSS>.png`.
  If it exists it's reused; otherwise a new one is made with
  `xournalpp-thumbnailer` (`.xopp`) or `pdftoppm -f 1 -singlefile -png -r 100`
  (PDF), then the older thumbnails with the same hash are deleted. Because the
  mtime is in the name, editing a notebook automatically invalidates its
  thumbnail. It's all one shell script per thumbnail. The PNG is written to a
  hidden temporary file and moved into place only once it's complete, so an
  interrupted run can't leave a broken PNG that looks cached. Requests for a
  thumbnail that's already being made wait for that run
  (`pendingThumbnails`) rather than starting another.
- `templateDir` comes from `StandardPaths.AppDataLocation`, which for
  Quickshell resolves to `~/.local/share/quickshell`; the `.substring(7)` strips
  the `file://` prefix.
- **Recents** live in a plain JS array, written through to a `JsonAdapter`
  (`Quickshell.statePath("notebooks.json")`) and read back in `onLoaded`.
  The array is the source of truth because, within one handler, reading an
  adapter's list right after assigning it can return a stale or even garbled
  value, so chained read-modify-writes on the adapter lose entries. (A single
  change that's read back later is fine, which is why `LauncherState`, with
  one change per tap, gets away with it.) `move()` and `trash()` update recents
  on success.
- **Search index**: one script runs `find` for folders, volumes (with mtimes,
  for thumbnails) and `notebook.json` files (their contents inlined, for
  display names and colours). Volumes are only files directly in a notebook,
  unless `Host.documentsAnywhere`: then files in plain folders are included,
  labelled with their folder, and folders and notebooks with no documents
  are left out. Only files with `Host.documentExtensions` are listed.
  Every entry has `keys`, its names plus those of its notebook and folders,
  lowercased.
- `createNewVolume` copies with the same no-overwrite check as `copy()` and
  only opens the new file once the copy has succeeded. If `lookupTemplate`
  finds no template at all, it reports that instead of failing in `cp`.
- `lookupTemplate` strips a trailing `.xopp` from the template name and uses
  `"default"` for an empty one.
- Callbacks may arrive after whoever asked is gone (a card scrolled out of
  its strip, an editor closed). The widgets check `if (!root)` (or their id)
  first, and use child `Timer`s rather than `Qt.callLater`, which would run
  after the object is destroyed.
- The file-management functions call back with an error message to show
  (stderr, or their own "already exists" message), or `""` on success.
  `writeMetadata` writes into the existing file rather than replacing it, so
  `NotebookMarker`'s file watch keeps working.


---

## Xournalpp

[`services/Xournalpp.qml`](../services/Xournalpp.qml) — opening volumes in
Xournal++ and knowing which are open. Only the tablet uses it: `Notebooks`
reads it behind `Host.tablet ? … : …`, so on the desktop it's never loaded.

```
open(file)                 switch to its window if open, else xournalpp <file> (detached); use Notebooks.open
openFiles                  { path: HyprlandWorkspace } of volumes open in Xournal++
opening                    { path: time } launched, window not there yet
isOpen(path) / hasOpenInside(dir)
volumeShown(path)          signal: its window appeared, or open() switched to it
openTimedOut(path)         signal: no window within openTimeout (15 s)
```

- **Open files**: an `Instantiator` makes one object per Hyprland workspace
  named `doc:…` (see the hook in [notebooks.md](notebooks.md#open-notebook-tabs)).
  Each takes the pid from the end of the name, reads `/proc/<pid>/cmdline`
  (and `cwd`, for relative paths) for the file the process was started with,
  and watches the window title, which names another file after Save As.
  `updateOpenFiles()` rebuilds `openFiles` from them and resolves pending
  `opening` entries; a 1 s timer expires the rest after `openTimeout`.

---

## Iwd

[`services/Iwd.qml`](../services/Iwd.qml) — Wi-Fi through iwd's D-Bus API.
See [connectivity.md](connectivity.md#wi-fi-iwd).

---

## Rfkill

[`services/Rfkill.qml`](../services/Rfkill.qml) — radio kill switches. See
[connectivity.md](connectivity.md#airplane-mode-rfkill).

```
devices: [{ id, type, device, soft, hard }]   from rfkill -J, live via rfkill event
available                                      there is a Wi-Fi or Bluetooth radio
airplaneMode                                   every Wi-Fi and Bluetooth radio is blocked
hardBlocked                                    a hardware switch is off
blocked(type)
radiosBeforeAirplane                           { wlan, bluetooth } that were on, or null
setAirplaneMode(on, cb)                        block all / unblock what was on; cb(ok, message)
unblock(type, cb)
```

Bluetooth has no service of its own: Quickshell's `Quickshell.Bluetooth`
already exposes BlueZ as live objects.

---

## Vpn

[`services/Vpn.qml`](../services/Vpn.qml) — VPN profiles (GlobalProtect,
OpenConnect, WireGuard) and which are connected. See
[connectivity.md](connectivity.md#vpn).

```
profiles: [{ id, name, type, interface, server, gateway, user, asGateway, hip, protocol }]
links                                  interface names, from ip -j link, live via ip monitor link
connectedProfiles, anyConnected        a profile is connected while its interface exists
pending: { id: "connecting" | "disconnecting" }, anyPending
state(profile)                         connecting | disconnecting | connected | disconnected
lastUsed                               what the quick toggle connects
helperInstalled, checkHelper()         /usr/local/bin/corium-vpn exists
needsPassword(profile)
saveProfile(id, fields)                returns the profile or an error string
removeProfile(profile), validate(profile)
connect(profile, password, cb)         pkexec corium-vpn up …; cb(ok, message)
disconnect(profile, cb)
details(profile, cb)                   { ipv4, ipv6, dns, domains, allTraffic, routes }
```

---

## Tailscale

[`services/Tailscale.qml`](../services/Tailscale.qml) — whether Tailscale is
up, the tailnet's devices and the exit node. Not a `Vpn` profile: tailscaled
keeps `tailscale0` whether it's up or not, so the state comes from `tailscale
status --json`. See [connectivity.md](connectivity.md#tailscale).

```
installed, daemonRunning               tailscale is on PATH / tailscaled answered the last read
backendState                           NoState, NeedsLogin, NeedsMachineAuth, Stopped, Starting, Running
running, needsLogin, authUrl
tailnet, magicDnsSuffix, self          self: { name, dnsName, ips, os, online }
peers                                  [{ id, name, dnsName, ips, os, online, exitNode, exitNodeOption, lastSeen }]
exitNodes, currentExitNode             exit node options / the one in use, or null
health                                 tailscaled's warnings
pending                                "up" | "down" | "exit-node" while a command runs
watching                               set by the VPN tab while shown: also reread every 5 s
up(cb), down(cb), setExitNode(peer, cb)   cb(ok, message)
copy(text)                             wl-copy
```

The bar's VPN shield counts Tailscale only while an exit node is in use
(`VpnPage.tunnelUp`); `TailscaleIndicator` shows whenever it's `running`, and
pulses while `pending` is `up`/`down` or the state is `Starting`.

---

## CalendarEvents

[`services/CalendarEvents.qml`](../services/CalendarEvents.qml) — client for the
`corium-calendar` helper. See [calendar.md](calendar.md).

```
ready: bool                        helper has loaded events and answers requests
updated()                          signal: events may have changed, fetch again
fetch(fromDate, toDate, cb)        cb({ events, calendars }) or cb(null)
```

---

## Timers

[`services/Timers.qml`](../services/Timers.qml) — any number of countdown timers.

Each timer is a plain object:

```js
{ id, label, duration, endsAt, remaining, paused, sound }   // times in ms
```

A **running** timer's truth is `endsAt` (an absolute `Date.now()` timestamp);
a **paused** timer's truth is `remaining`. Pausing computes `remaining` from
`endsAt`; resuming sets `endsAt = now + remaining`. Because only timestamps are
stored, timers keep counting through reloads and while Quickshell is closed.

```
timers                        the list (read-only; change it through the functions)
active / counting             any timer / any running timer
almostDone                    a running timer is within warnThreshold
now                           ticks every 250 ms while something is counting
start(ms, label, sound)
pause(id) / resume(id) / cancel(id) / addTime(id, ms) / setSound(id, sound)
remaining(t) / progress(t) / warnThreshold(t)
format(ms)    "4:05", "1:02:03"
describe(ms)  "1 h 30 min"
soundFile     /usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga
```

- `warnThreshold` is the last 20 % of the duration, clamped to 5 s – 1 min.
- `addTime` grows `duration` too, so the progress bar stays truthful.
- Every 250 ms (only while some timer is running) `finishDue()` removes
  expired timers and notifies: `notify-send --urgency=critical --app-name=Clock`,
  plus `pw-play <soundFile>` if the timer asked for sound.
- On load, timers that expired while Quickshell wasn't running are reported
  once with "finished at HH:mm" and **no** sound (anything more than 5 s late
  counts as late).
- All mutations go through `save(list)` which replaces the whole array on the
  `JsonAdapter`; that's what triggers the write and the UI update. Don't mutate
  timer objects in place.

---

## Stopwatch

[`services/Stopwatch.qml`](../services/Stopwatch.qml)

```
running, started
startedAt     Date.now() when last started
accumulated   ms counted before that
laps          cumulative totals at each lap press, oldest first
elapsed(now)  accumulated + (running ? now - startedAt : 0)
start() / pause() / lap() / reset()
format(ms)    "01:23.45", "1:02:03.45"
```

Same timestamp idea as Timers. The service doesn't tick; the page calls
`elapsed(Date.now())` as often as it wants to redraw.

It's saved with `FileView.setText(JSON.stringify(...))` and loaded
synchronously (`blockLoading: true`) in `Component.onCompleted`, rather than
with `JsonAdapter`. The comment in the file explains: `JsonAdapter` didn't
reliably keep several properties written back-to-back, nor load an object held
in a `var`. If you're tempted to "clean it up" to match Timers, that's why it
isn't.

---

## SystemStats

[`services/SystemStats.qml`](../services/SystemStats.qml) — samples
`cat /proc/stat /proc/meminfo` every 2 s (`interval`), and
`df` every 30 s.

```
cpu, memory, swap                 0–100
memoryTotal/Used, swapTotal/Used  bytes
filesystems                       [{ mount, size, used, available }] (bytes), by mount point
cores                             number of cpuN lines
cpuHistory, memoryHistory, swapHistory   last 300 samples (10 min), oldest first
formatBytes(n)                    "1.2 GiB", "340 MiB"
```

- CPU % is from the delta of the aggregate `cpu` line between two samples;
  idle = idle + iowait.
- Memory "used" is `MemTotal - MemAvailable` (like `free`), so reclaimable
  cache isn't counted.
- `filesystems` comes from `df -l -B1`, excluding tmpfs, devtmpfs, efivarfs,
  ramfs, overlay and squashfs, anything of size 0, and `/boot`, `/efi` and
  below. One entry per device
  (the shortest mount point), so btrfs subvolumes and bind mounts show once.
- It runs all the time (not only while the popup is open), since the bar
  meters need it.

---

## Network

[`services/Network.qml`](../services/Network.qml) — the network interfaces,
read every 2 s with `ip -j -s addr`, `/sys/class/net/*` (physical or not,
wireless, `speed`) and `ip -j route show default`, plus the nameservers in
`/etc/resolv.conf` (watched). It only reads; nothing here changes the network.

```
interfaces          [{ name, kind, up, carrier, speed, mac, ipv4, ipv6, rxRate, txRate, rxTotal, txTotal }]
                    kind: ethernet / wifi / vpn / other; lo, veth*, br-*, docker*, virbr* left out
primary             the default route's interface (else the first wired one with a cable), or null
gateway, dns        of the default route / from resolv.conf
online              primary has a carrier and an address
rxHistory/txHistory primary's bytes/s, 300 samples (10 min)
formatRate(b/s)     "3.2 kB/s" (decimal units)
formatSpeed(Mb/s)   "1 Gb/s"
```

Rates are the difference between two samples' byte counters over the time
between them.

---

## Sensors

[`services/Sensors.qml`](../services/Sensors.qml) — temperatures every 3 s:
a single `grep -sH .` over every hwmon chip's name, device model (drives) and
`temp*_input/_label/_crit/_max` file (one process per reading, however many
sensors there are). The GPU comes from one long-running `nvidia-smi
--query-gpu=… -lms 3000`, since starting nvidia-smi is the expensive part;
it's restarted a minute after it exits (or immediately fails, with no NVIDIA
GPU).

```
cpuTemp / cpuAvailable   k10temp Tctl/Tdie, zenpower, or coretemp "Package id 0"; NaN without a driver
cpuDetails               [{ label, temp }] the driver's other readings (Tccd1, cores, …)
gpu / gpuTemp            { name, temp, utilization, fan, power, powerLimit, memoryUsed, memoryTotal } (MiB, W, %), or null
drives                   [{ name, temp, high }] NVMe composite readings, drivetemp
others                   [{ name, label, temp, high }] everything else (known chips get readable names)
cpuHistory/gpuHistory    °C, 200 samples (10 min), NaN where there was no reading
gpuMemoryHistory         GPU memory used, 0–100, same samples (0 without a GPU reading)
```

The desktop's Ryzen needs the `k10temp` module loaded for a CPU reading
(`/etc/modules-load.d/k10temp.conf`).

---

## Thunderbird

[`services/Thunderbird.qml`](../services/Thunderbird.qml) — Thunderbird for
the desktop's email button. Nothing is polled.

```
running        a Thunderbird window exists (Hyprland toplevels)
shown          special:email is showing on some monitor
unread         unread messages over all inboxes; accounts: [{ account, unread }]
profileDir     the profile in use
toggle()       toggle_special("email") if running, else start /usr/bin/thunderbird
```

- **Shown** comes from Hyprland's `activespecial>>special:email,DP-1` events
  (`Hyprland.rawEvent`), seeded by one `hyprctl monitors -j` at startup.
- **Profile**: the `Default=` of `~/.thunderbird/installs.ini`, else the
  profile `profiles.ini` marks `Default=1`.
- **Unread**: Thunderbird keeps each folder's unread count in its summary
  file (`ImapMail/<account>/INBOX.msf`, `Mail/<account>/Inbox.msf`, Mork
  format) as the `numNewMsgs` column. Mork only appends, so the last value
  written is the current one; the column's id differs per file, values are
  hex and may be references to atoms defined earlier. A small Python script
  (`python3 -I -c`) reads them; the "smart mailboxes" unified inbox is
  skipped, since it totals the others. `inotifywait -m` on the account
  folders (only those that exist) reports summaries being written, and each
  burst triggers one recount. It's as current as Thunderbird keeps the
  summaries, usually within minutes.

---

## Dunst

[`services/Dunst.qml`](../services/Dunst.qml) — dunst's notification history
and do-not-disturb state. It doesn't poll: a long-running `gdbus monitor` on
`org.freedesktop.Notifications` prints a line for every signal dunst sends
(PropertiesChanged for `historyLength`, `displayedLength`, `paused`, …), and
each burst triggers one reread (`dunstctl history`, `is-paused`,
`count waiting`, and `/proc/uptime`). If dunst goes away the monitor is
restarted every 5 s.

```
history          [{ id, appName, summary, body, iconPath, urgency, time }] newest first; markup stripped
paused / waiting do-not-disturb, and how many it's holding back
available        dunst answered the last reread
unseen           how many in history are newer than the last one seen; markSeen()
remove(id) / clear() / setPaused(bool)    via dunstctl
activate(notification)   bring up the app that sent it, then remove it (see below)
```

dunst stamps notifications with the monotonic clock in µs; the uptime read
with the history turns that into a wall-clock `time`.

**Clicking a notification** can't run its action: once a notification has
closed, dunst doesn't send `ActionInvoked` for it any more (re-showing it
with `history-pop` and invoking the action sends nothing), and apps have
stopped listening by then. So `activate()` brings up the app instead: it
matches the notification's app name, and the id and startup class of the
desktop entry `DesktopEntries.heuristicLookup` finds for it, against
`hyprctl clients -j` window classes (normalized; equal or one inside the
other, so "Thunderbird" finds `org.mozilla.Thunderbird`), focuses the most
recently used match (`focusHistoryID`), and with no window launches the
desktop entry (which brings single-instance apps like Discord out of the
tray).

---

## Style

[`services/Style.qml`](../services/Style.qml) — popup sizes and interaction
per machine: touch-sized on the tablet, compact with hover on the desktop
(`compact` is `Host.desktop`). See
[architecture.md](architecture.md#touch-first-on-the-tablet-compact-on-the-desktop).

```
compact: bool                    the desktop's compact, mouse-driven style
s(n)                             control geometry: n on the tablet, 0.72·n on the desktop
w(n)                             content widths: n, or 0.85·n
f(n)                             text and glyphs ≥ 16 px: n, or 0.83·n
controlHeight                    44 / 30   buttons, chips, fields, tab bar
rowHeight                        48 / 34   tappable list rows
sliderHeight                     42 / 22   FillSlider
iconButtonSize                   44 / 28
radius, largeRadius              10 / 7 and 14 / 10
popupRadius                      28 / 18   OrganicPopUp's corners
popupPadding, sectionSpacing     16 / 12 and 14 / 10
iconSize                         18 / 15   glyphs in buttons and rows
hover, cursor                    hover highlights and the pointing-hand cursor (desktop only)
accent, accentPressed, hoverColor, hoverLight
```

Most popups were converted from literal sizes mechanically, so they use
`s()`/`w()`/`f()` on the old numbers rather than the named sizes.

---

## VoiceEffects

[`services/VoiceEffects.qml`](../services/VoiceEffects.qml) — simple voice
effects for calls, applied by the running EasyEffects through its local
server, `$XDG_RUNTIME_DIR/EasyEffectsServer` (a Quickshell `Socket`, one
connection kept open).

```
definitions                      the six effects: id, plugin (+ index for a second instance), label, icon, optional slider and fixed settings
state: { id: { on, value } }     read back from EasyEffects by refresh()
isOn(id), valueOf(id), activeCount
installed, running, ready        easyeffects on $PATH; server connected; every plugin in the input chain
missing, currentChain            effects whose plugin is missing; chain from easyeffectsrc (for the setup text)
settingUp, error
refresh()                        reconnect if needed and read every effect's bypass and value
setOn(id, on), setValue(id, v)   bypass the plugin or not; write the slider's mapped settings (≤ every 50 ms)
allOff(), setUp(), start()       start: easyeffects --service-mode --hide-window
```

| Effect | Plugin | Slider → settings | Fixed at setup |
| --- | --- | --- | --- |
| Pitch | `pitch` | −12…+12 → `semitones` | — |
| Echo | `delay` | 50–600 ms → `timeL`, `timeR` | dry 0 dB, wet −6 dB |
| Reverb | `reverb` | 0–100% → `amount` −30…0 dB | — |
| Underwater | `filter` instance 1 | 0–100% → `frequency` 1200…250 Hz (log) | low-pass (`type` 0), slope x4, quality 30 |
| Radio | `filter` | — | band-pass (`type` 5), 1.5 kHz, width 2.5, slope x2 |
| Denoise | `rnnoise` | — | — |

The server's protocol, one line per message: `get_property:input:<plugin>:0:<key>`
answers one line (the value, or `error_plugin_not_found` /
`error_property_not_found`); `set_property:input:<plugin>:0:<key>:<value>` and
`load_preset:input:<name>` answer nothing. Replies are matched to requests
with a FIFO of callbacks, so only `get_property` pushes one
(`get_global_bypass` answers without a newline and isn't used). An effect's `instance()` is `<plugin>:<index>` (Underwater is `filter:1`, a
second filter after Radio's), its `chainName()` `<plugin>#<index>`. Names are the
settings' camelCase names (`semitones`, `bitReduction`); enums take their
index. Ranges come from EasyEffects' kcfg files (`src/contents/kcfg/` in its
source, v8.3.3).

**Setting up.** The socket can't add plugins, so `setUp()` writes an input
preset, `~/.local/share/easyeffects/input/corium-voice.json`, with the six
plugins (noise removal first) all bypassed except pitch, which keeps its
current state, and loads it. That replaces EasyEffects' input chain (the
section names what it would remove). Plugins missing from a preset get their
defaults; the fixed settings and initial slider values are then written over
the socket. After that, EasyEffects saves every change itself.

**Turning an effect off resets it**: the slider goes back to its starting
value (Pitch +10 st, Echo 250 ms, Reverb 60%, Underwater 50%), and `refresh()`
shows off effects at that value whatever EasyEffects holds.

**An EasyEffects crash to avoid.** In 8.3.3, toggling the pitch plugin's
bypass makes a worker thread delete and recreate its SoundTouch object
without holding the plugin's lock (`Pitch::init_soundtouch`, called from
`setup()`), so a `semitones` write arriving then uses the freed object and
EasyEffects segfaults (`Pitch::set_semitones` → `AAFilter::calculateCoeffs`).
It only happens once the plugin has run (its sample rate is set). So values
are written *before* un-bypassing (the new object reads them), turning off
only flips bypass, and slider writes wait `settleMs` (300 ms) after a toggle
(`toggledAt`). EasyEffects saves its settings only on a clean exit, so after
a crash its input chain and values are back to older ones; see below.

**Persistence.** The bar, not EasyEffects, is the record of which effects
are on: `voice-effects.json` in Quickshell's state directory holds
`setUp` and `effects` (`{ id: { on, value } }` for the ones that are on),
written on every toggle and after each slider write. Whenever the socket
connects (bar start, EasyEffects back after a restart or crash, retried
every 3 s while disconnected; deferred until the file has loaded),
`refresh(true)` restores it: if the last loaded input preset
(`get_last_loaded_preset:input`) isn't `corium-voice`, or a plugin is
missing, it reloads the preset (all bypassed; at most twice per
connection), then rewrites every effect's fixed settings and turns the
saved effects back on, values first. A plugin answering isn't enough to
know it's in the chain: EasyEffects keeps the settings of plugins a later
preset dropped, which is why the preset name is checked. While connected,
the popup's `refresh()` adopts EasyEffects' state and saves it instead, so
changes made in EasyEffects' window are kept, and another preset loaded
there isn't overridden: the section says so and offers "Set up", which
reloads ours with the saved effects. EasyEffects does save on a clean stop (SIGTERM, e.g. `systemctl --user
restart pulseeffects` or logging out), so the restore matters after a crash,
a kill or a power loss. Checked on the desktop: a bar reload (Pitch back on
~1 s later); a clean EasyEffects restart; EasyEffects started with its
settings put back to the pre-setup state (no preset, `plugins=pitch#0`, no
plugin files), which the running bar noticed and restored in 3.7 s (the
3 s reconnect retry, then the preset reload); EasyEffects forgetting values;
and another preset loaded.

EasyEffects builds its input chain only while something records from its
source, so the plugins' PipeWire nodes (`ee_sie_*`) come and go; the
settings don't.

---

## Sound

[`services/Sound.qml`](../services/Sound.qml) — audio through Quickshell's
PipeWire integration.

```
sink, source                     Pipewire.defaultAudioSink / defaultAudioSource
sinks: [PwNode]                  type AudioSink, minus "DisplayPort" outputs
sources: [PwNode]                type AudioSource
playbackStreams: [PwNode]        type AudioOutStream, minus our own
recordingStreams: [PwNode]       type AudioInStream, minus our own
micUsers, micInUse               recording streams linked from a non-sink node
easyEffectsRouting: bool         EasyEffects' sink exists (it undoes moves)
maxVolume                        1.5, for the device sliders
meterUsers, meterTick            shared 20 Hz clock for LevelMeters, running only while one is
monitoring: bool                 play the default microphone through the default output (pw-loopback)
deviceOf(stream)                 the node a stream is linked to, or null
deviceLabel(node, list)          nickname, or description when the nickname isn't unique in list
appName(stream), streamTitle(stream), appIcon(stream)
volumeIcon(volume, muted), micIcon(muted), snap(volume)
moveStream(stream, device)       pactl move-sink-input / move-source-output
```

A `PwObjectTracker` holds every device and stream, without which their
volume, mute and properties aren't live.

- **Which nodes count.** Quickshell types PipeWire's internal and virtual
  sources (the Scarlett's raw multi-channel source, EasyEffects' source) as
  `Untracked`, so `sources` leaves them out. EasyEffects' sink is a normal
  `AudioSink` and is listed.
- **Our own streams.** `PwNodePeakMonitor` (the Input page's meter) creates a
  recording stream named `quickshell`; `ours()` drops it, or the mic
  indicator would light up whenever the meter runs.
- **Mic in use** is decided from `Pipewire.linkGroups`: a recording stream
  counts when something that isn't a sink feeds it, so screen recorders
  capturing desktop audio (a sink's monitor) don't light the indicator.
- **A stream's device** is whatever non-stream node it's linked to. That is
  often not in `sinks`/`sources`: apps record from EasyEffects' source.
- **Microphone monitor.** `monitoring` runs `pw-loopback` with `--capture`
  set to EasyEffects' source when it exists (what apps record, effects
  included), otherwise the default source's name and no playback target (so it plays to
  the default sink, or EasyEffects' sink here), 20 ms latency. Each run is its
  own `Process`, created when monitoring turns on or the default microphone
  changes, so an old run's late exit isn't taken for the new one failing; an
  unexpected exit turns `monitoring` off. With no microphone it waits for
  one. Quickshell doesn't kill a `Process`'s child when the shell exits, so
  it runs under `setpriv --pdeathsig TERM` (checked: none left after a quit
  or `kill -9`), and `Component.onDestruction` stops it on a reload. Its
  capture stream (`corium-mic-monitor-capture`) is one of `ours()`, so it
  doesn't light the mic indicator; its playback stream stays in
  `playbackStreams` as "Microphone monitor".
- **Moving** an app: Quickshell can't relink nodes, so `moveStream` runs
  `pactl`; pipewire-pulse's sink-input / source-output index is the node's
  `object.serial`. WirePlumber remembers the choice for that app.

---

## PopupState

[`services/PopupState.qml`](../services/PopupState.qml)

```
current: Item                    the BarPopupButton whose popup is open, or null
```

Keeps a single bar popup open at a time. A `BarPopupButton` sets itself as
`current` when its `popupVisible` turns true, and closes when `current` becomes
anything else. `PopupCloser` (over each bar) sets it to `null` when the bar is clicked.
