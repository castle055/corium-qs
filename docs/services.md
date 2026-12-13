# Services

Singletons in [`services/`](../services), registered in
[`services/qmldir`](../services/qmldir). Each section lists what the service
exposes and how it gets its data. The two large ones have their own pages:
[Iwd, Rfkill and Vpn → connectivity.md](connectivity.md), [CalendarEvents → calendar.md](calendar.md).

| Service | Used by | Persists to |
| --- | --- | --- |
| [`LauncherState`](#launcherstate) | AppLauncher | `launcher.json` |
| [`Xournalpp`](#xournalpp) | notebook components, NotebookLauncher | `notebooks.json` (recent volumes) |
| [`Iwd`](#iwd) | Connectivity (WifiPage) | — (iwd's own storage) |
| [`Rfkill`](#rfkill) | Connectivity, BluetoothPage | `airplane.json` |
| [`Vpn`](#vpn) | Connectivity (VpnPage) | `vpn.json` (profiles, last used) |
| [`CalendarEvents`](#calendarevents) | Clock | — |
| [`Timers`](#timers) | Clock, TimersPage | `timers.json` |
| [`Stopwatch`](#stopwatch) | StopwatchPage | `stopwatch.json` |
| [`SystemStats`](#systemstats) | SysMonitor, ProcessesPage | — |
| [`PopupState`](#popupstate) | BarPopupButton, Bar | — |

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

## Xournalpp

[`services/Xournalpp.qml`](../services/Xournalpp.qml) — everything that touches
notebook files, and which of them are open in Xournal++. Details of the
notebook model are in [notebooks.md](notebooks.md).

```
open(file)                                         switch to its window if open, else xournalpp <file> (detached)
openFiles                                          { path: HyprlandWorkspace } of volumes open in Xournal++
opening                                            { path: time } launched, window not there yet
isOpen(path) / hasOpenInside(dir)
volumeShown(path)          signal                  its window appeared, or open() switched to it
openTimedOut(path)         signal                  no window within openTimeout (15 s)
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
buildIndex(base, cb)                               cb({ folders, notebooks, volumes }) for search
folderSummary(dir, cb)                             cb({ notebooks, folders }) directly inside
listVolumes(dir, cb) / fileInfo(path, cb)          volume file names / { size, modified }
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
- **Open files**: an `Instantiator` makes one object per Hyprland workspace
  named `doc:…` (see the hook in [notebooks.md](notebooks.md#open-notebook-tabs)).
  Each takes the pid from the end of the name, reads `/proc/<pid>/cmdline`
  (and `cwd`, for relative paths) for the file the process was started with,
  and watches the window title, which names another file after Save As.
  `updateOpenFiles()` rebuilds `openFiles` from them and resolves pending
  `opening` entries; a 1 s timer expires the rest after `openTimeout`.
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
  display names and colours). Volumes are only files directly in a notebook.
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

## PopupState

[`services/PopupState.qml`](../services/PopupState.qml)

```
current: Item                    the BarPopupButton whose popup is open, or null
```

Keeps a single bar popup open at a time. A `BarPopupButton` sets itself as
`current` when its `popupVisible` turns true, and closes when `current` becomes
anything else. `Bar.qml` sets it to `null` when the bar is clicked.
