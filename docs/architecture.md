# Architecture

## Quickshell in two paragraphs

Quickshell is a Qt/QML shell toolkit for Wayland. You point it at a folder
(`quickshell -c corium` looks in `~/.config/quickshell/corium`) and it loads
`shell.qml`. Windows are `PanelWindow`s, which are wlr-layer-shell surfaces
(bars, overlays) rather than normal app windows. It watches the folder and
**hot-reloads** the whole config when a file is saved; errors show up in the
terminal Quickshell was started from (or its log).

The parts of Quickshell this config uses:

| Quickshell feature | Used for |
| --- | --- |
| `PanelWindow`, `Variants`, `Quickshell.screens` | The bar (one per screen) and every popup |
| `WlrLayershell` | Popup layer (`Top`) and keyboard focus mode |
| `Process`, `StdioCollector`, `SplitParser` | Running every external command |
| `Quickshell.execDetached` | Fire-and-forget commands (launching apps, `notify-send`, `brightnessctl set`, …) |
| `FileView` + `JsonAdapter` | Persisted state files and reading `notebook.json` |
| `Quickshell.statePath()` | Where state files go (`~/.local/state/quickshell/by-shell/<hash>/`) |
| `Quickshell.shellDir` | Finding `helpers/build/…` relative to the config |
| `ScriptModel` | Turning a JS array into a model that diffs nicely in `Repeater`s |
| `Quickshell.Hyprland` | Workspaces, window list, `Hyprland.dispatch`, raw events (Thunderbird's scratchpad) |
| `Quickshell.Services.Pipewire` | Audio |
| `Quickshell.Services.Mpris` | Media (desktop) |
| `Quickshell.Bluetooth` | Bluetooth tab (BlueZ) |
| `Quickshell.Services.UPower` | Battery and power profiles |
| `Quickshell.Services.SystemTray` | Tray icons |
| `DesktopEntries` | App launcher |

`shell.qml` starts with `//@ pragma UseQApplication`, which makes Quickshell use
a `QApplication` instead of a `QGuiApplication`, for the bits that rely on Qt
Widgets. (It was added for the tray's native menus; the tray now draws its
menus in its own popup.)

## Object tree

`shell.qml` loads one of two bar layouts, picked by the
[`Host`](services.md#host) service (hostname, or `$CORIUM_HOST`):

```
shell.qml (Scope)
├─ widgets/TabletBar.qml (Scope)          Host.tablet
│  └─ Variants over Quickshell.screens
│     └─ PanelWindow "bar"  — anchored top/left/right, Host.barHeight (48 px) tall, black
│        ├─ RowLayout
│        │  ├─ NotebookLauncher ─┐ (BarPopupButton, popup on the left, full height)
│        │  ├─ AppLauncher      ─┘ (BarPopupButton, popup on the left, full height)
│        │  ├─ Workspaces           (1–5)
│        │  ├─ OpenNotebooks        (fills remaining width)
│        │  └─ RowLayout            (the right side, groups split by BarSeparators)
│        │     ├─ ScreenshotTool, OnScreenKeyboardToggle
│        │     ├─ Connectivity, Brightness, Audio   (BarPopupButtons)
│        │     ├─ Battery, SysMonitor               (BarPopupButtons)
│        │     └─ Notifications, Clock, SysTray     (dunst history; BarPopupButtons)
│        └─ PopupCloser             (ignores the keyboard toggle)
└─ widgets/DesktopBar.qml (Scope)         Host.desktop
   └─ Variants over Quickshell.screens
      └─ PanelWindow "bar"  — 34 px tall
         ├─ RowLayout
         │  ├─ NotebookLauncher, AppLauncher   (read-only PDF and Markdown browser over ~/Notes)
         │  ├─ Workspaces           (the monitor's 10: 1–10 or 11–20)
         │  ├─ WindowList           (windows on the monitor's workspace; fills remaining width)
         │  └─ RowLayout            (the right side, groups split by BarSeparators)
         │     ├─ Media                       (MPRIS; hidden when nothing has a track)
         │     ├─ Audio, NetworkStatus        (NetworkStatus: desktop only)
         │     ├─ SysMonitor, Temperatures    (Temperatures: desktop only)
         │     └─ Email, Notifications, Clock, SysTray (Email: Thunderbird scratchpad, desktop only; SysTray: a popup)
         └─ PopupCloser
```

Each `BarPopupButton` owns an `OrganicPopUp`, which is its *own*
`PanelWindow`. So every popup-capable widget has a (normally invisible)
full-screen layer surface. Order in the bar is just the order in
[`TabletBar.qml`](../widgets/TabletBar.qml) or
[`DesktopBar.qml`](../widgets/DesktopBar.qml); rearrange items there.

## The popup pattern

Nearly every interactive widget is built the same way. Understanding these two
files explains most of the UI.

### [`widgets/utils/BarPopupButton.qml`](../widgets/utils/BarPopupButton.qml)

An `Item` that is the bar slot. It:

- draws a `#222222` highlight behind itself while its popup is open,
- has a full-size `MouseArea` that sets `popupVisible = true` on click,
- contains an `OrganicPopUp` whose `visible` follows `popupVisible` and which
  sets it back to `false` on `dismissed`. The popup's `screen` is bound to the
  screen of the bar window the button sits in (via the `QsWindow.window`
  attached property), so with several monitors each popup opens on its own
  bar's screen.
- registers itself in the `PopupState` service while open. Only one popup is
  open at a time (across all bars): opening one closes the previous one.

To close the popup from inside its content (e.g. after an action), set
`root.popupVisible = false` on the `BarPopupButton`. It has no `dismissed()`
signal of its own; that's on the inner `OrganicPopUp`.

Properties a widget sets:

| Property | Meaning |
| --- | --- |
| `popup` | The popup's content (alias to `OrganicPopUp.content`). Give it an `implicitWidth`/`implicitHeight`; the popup sizes itself from those. |
| `popupVisible` | Open/closed. Widgets watch `onPopupVisibleChanged` to refresh data when opened. |
| `leftSide` | Popup hangs off the left edge of the screen instead of the right. |
| `fullHeight` | Popup background goes all the way to the bottom of the screen. |
| `keyboardFocus` | Let text fields in the popup take keyboard focus (needed for search/name fields, and for the on-screen keyboard to type into them). |

Whatever else you put inside a `BarPopupButton` (icons, text) is what shows in
the bar. A widget can add its own `MouseArea` on top to handle wheel events or
extra click behaviour (Brightness does).

### [`widgets/utils/OrganicPopUp.qml`](../widgets/utils/OrganicPopUp.qml)

A `PanelWindow` anchored to all four edges on the `Top` layer with
`ExclusionMode.Ignore`, fully transparent. That gives it the whole screen, so:

- a `MouseArea` behind everything emits `dismissed()` on any click outside the
  panel (tap-outside-to-close);
- its input `mask` leaves out the bar strip (top `Host.barHeight` px), so bar
  clicks reach the bar. A
  [`PopupCloser`](../widgets/utils/PopupCloser.qml) on top of the bar closes the open popup
  on any press and lets the press through, so clicking another popup button
  swaps popups. A press on the open popup's own button is swallowed, so it
  just closes. Presses on the items in its `ignored` list (the tablet's
  on-screen keyboard toggle) leave it open, so the keyboard can be toggled
  while a popup asks for text;
- a second `MouseArea` the size of the panel swallows clicks inside it;
- a `Shape` draws the black panel. Its top edge sits at `y: Host.barHeight` (bar bottom)
  with a **concave** corner where it meets the bar and **convex** rounded
  bottom corners, so it looks like it grows out of the bar. `radius`
  (`Style.popupRadius`: 28 on the tablet, 18 on the desktop) controls both. `leftSide` mirrors the shape with a `Scale { xScale: -1 }`.
  With `fullHeight`, the shape runs to the screen bottom and the bottom corner
  next to the screen edge is squared off.
- the content goes into a `Column` (`default property alias content`) placed
  at the panel's position.

Keyboard focus: `WlrKeyboardFocus.OnDemand` if `keyboardFocus` is set,
otherwise `None`.

### The bar height

The bar height is `Host.barHeight` (48 px on the tablet, 34 on the desktop).
Everything that depends on it reads it from there: the bars, the square bar
buttons, `BarPopupButton`, `OrganicPopUp` (panel position, input mask) and
the full-height popups (`screen.height - Host.barHeight` in NotebookLauncher,
AppLauncher, SysMonitor). The controls inside popups keep their touch sizes
on both machines.

## Services

`services/` holds `pragma Singleton` QML files registered in
[`services/qmldir`](../services/qmldir). Widgets import them with
`import "../services"` (or `"../../services"` from subfolders) and use them by
name (`Iwd.networks`, `Timers.start(...)`).

A thing goes into a service when it has state that should outlive a popup,
is shared by several widgets, or wraps a non-trivial system API. Simple
one-widget polling (brightness, the process list) stays in the widget.

**When adding a service**, add a line to `services/qmldir` too. Quickshell
also detects `pragma Singleton` on its own (that's how
[`widgets/Time.qml`](../widgets/Time.qml) works without a qmldir), but keep
the qmldir in sync so the language server and imports stay predictable.

See [services.md](services.md) for each one.

## Recurring patterns

### Running commands

There is no shared "run" helper; each place that runs commands does it one of
three ways:

1. **A declared `Process`** with a fixed or reassigned `command`, started by
   setting `running = true`, output read with
   `stdout: StdioCollector { onStreamFinished: … }`. Used for periodic polls
   (SystemStats, Brightness, ProcessesPage, ServicesPage, Time).
2. **A dynamically created `Process` per call**, wrapped in a
   `run(command, callback)` function that creates it from a `Component`, calls
   `callback(exitCode, stdout, stderr)` and destroys itself. `Iwd.qml`,
   `Notebooks.qml`, `Xournalpp.qml`, `Vpn.qml`, `Tailscale.qml`, `Rfkill.qml`,
   `Dunst.qml` and `ServicesPage.qml` each have their own copy (the callback's
   arguments vary); Iwd's also supports stdin input and a timeout. Use this when several calls may be in flight at once.
3. **`Quickshell.execDetached([...])`** when the result doesn't matter.

Shell snippets are run as `["sh", "-c", script, "$0", "$1", …]` with values
passed as positional arguments rather than spliced into the script. Keep doing
that; it's what keeps file names with spaces/quotes from breaking things.

### Long-running children

These services keep a child process alive and react to its output line by line
with `SplitParser`:

- `Iwd`: `gdbus monitor --system --dest net.connman.iwd` — any line → debounced refresh.
- `CalendarEvents`: `corium-calendar serve` — JSON-lines protocol.
- `Sensors` (desktop): `nvidia-smi … -lms 3000` — one CSV line per sample.
- `Thunderbird` (desktop): `inotifywait -m` on the profile's account folders
  — an inbox summary written → debounced recount of unread messages.
- `Dunst`: `gdbus monitor --session --dest org.freedesktop.Notifications`
  — any line → debounced reread of the history.
- `Vpn`: `ip monitor link` — any line → reread of the links 100 ms later.
- `Rfkill`: `rfkill event` — any line → reread of `rfkill -J` 100 ms later.
- `Tailscale`: `tailscale debug watch-ipn` — any output → `tailscale status
  --json` 300 ms later.

Each restarts its child on a timer if it exits.

### Persisted state

State that must survive reloads and restarts is stored as JSON under
`Quickshell.statePath(...)`, i.e. `~/.local/state/quickshell/by-shell/<hash>/`
where the hash is derived from the config path (moving the repo gives you
fresh state).

| File | Owner | How it's written |
| --- | --- | --- |
| `launcher.json` | `LauncherState` | `FileView` + `JsonAdapter`, `onAdapterUpdated: writeAdapter()` |
| `timers.json` | `Timers` | same |
| `stopwatch.json` | `Stopwatch` | plain `setText(JSON.stringify(...))`, read synchronously at startup (the comment in the file explains why `JsonAdapter` wasn't reliable there) |
| `notebooks.json` | `Notebooks` (recent volumes) | `FileView` + `JsonAdapter`, but kept in a plain array and written through, because reading the adapter's list right after assigning it in the same handler can give a stale value (see [services.md](services.md#notebooks)) |

Timers and the stopwatch store **wall-clock timestamps**, not tick counts, so
they keep running correctly through reloads and while Quickshell is not running.

Caches go to `~/.cache/quickshell/corium/` (notebook thumbnails, staged CA
certificates).

### Refresh only while visible

Measured on the desktop (two monitors, idle): about 0.5% of one core for the
bar plus 0.6% for the commands it polls, and roughly 200 MB PSS, most of it
Qt itself and the launchers' popups (built at startup for each screen).
Animations are the thing to watch: anything that animates redraws its whole
window at the frame rate while it runs, so the system monitor's meter
animations (400 ms every 2 s sample) cost about 2% of a core on their own
and are off on the desktop. `Graph` only draws while its popup is showing.

Expensive pages take an `active` property (`popupVisible && visible`) and only
run their timers while it's true: ProcessesPage, ServicesPage, StopwatchPage,
WifiPage (rescans) and BluetoothPage (device discovery). The clock's "now"
timer also only runs while the popup is open.

### Touch-first on the tablet, compact on the desktop

Popup sizes and interaction come from the
[`Style`](services.md#style) service, which has two sets of values:

- **Tablet** (touch, the original design): controls are ≥ 44 px tall; whole
  rows are tap targets; sliders are thick `FillSlider`s whose whole track is
  the handle, so tap or drag anywhere; nothing reacts to hover (on a
  touchscreen a tap would leave it stuck on).
- **Desktop** (mouse): the same controls are compact (30 px buttons, chips,
  fields and tabs; 34 px rows; ~¾ the paddings and radii), sliders are a slim
  track with a knob that grows under the pointer, and everything clickable
  highlights on hover with a pointing-hand cursor.

On the tablet every `Style` value and helper gives back the original number,
so its layout is unchanged pixel for pixel. When writing popup content:

- use the shared controls, `Style.controlHeight` / `rowHeight` / `radius` /
  `largeRadius` / `popupPadding` / `sectionSpacing` / `iconSize` where they
  fit, and wrap other sizes: `Style.s(n)` for control geometry (heights,
  buttons, icons, paddings, spacing, radii), `Style.w(n)` for content widths
  (popups, text columns), `Style.f(n)` for text and glyphs of 16 px and up.
  Body text (≤ 15 px) isn't scaled;
- use [`ClickArea`](../widgets/utils/ClickArea.qml) instead of `MouseArea`
  for anything clickable: it adds the desktop's hover tint and cursor (pass
  `tint: false` on hit areas larger than what they cover);
- the bar itself isn't affected: it was already sized per machine with
  `Host.barHeight` and `Host.buttonPadding`. Only popups use `Style`.

Also:

- lists freeze or stop refreshing while you're interacting (ProcessesPage
  freezes while a row is expanded so the "Kill" button doesn't move);
- swipe and wheel both change month in the calendar.

### Visual style

There's no theme file; colours are literals. The palette in use:

| Role | Colour |
| --- | --- |
| Bar and popup background | `black` |
| Cards / fields | `#1c1c1c`, `#262626`, `#292929`, `#303030` |
| Pressed | `#404040` / `#505050` |
| Divider | `#404040` |
| Primary text / secondary / tertiary | `white` / `#aaaaaa` / `#777777` |
| Accent (selection, sliders, focus borders, today) | `#80bfff` (pressed `#99ccff`), selected chip bg `#203040` |
| Warning | `#ffaa00` |
| Error / danger | `#ff5555`, `#ff7777`; danger button bg `#3a1a1a` |
| Success / running | `#77dd77` |
| Swap (system monitor) | `#c58aff` |

Icons are Nerd Font glyphs. Older files paste the glyph directly into the
string (invisible in some editors); newer ones use
`String.fromCodePoint(0xF….)`, which is easier to read and search for.
Look codepoints up at <https://www.nerdfonts.com/cheat-sheet>.

### Text from outside the bar is plain text

Every `Text` in `widgets/` sets `textFormat: Text.PlainText` unless it means
to render markup (the open-notebook marker's `StyledText`, the Markdown note
preview). QML's default, `AutoText`, renders anything that looks like HTML as
rich text, and many strings come from someone else: Wi-Fi and Bluetooth
names, window and media titles, notifications (`Dunst.plain()` decodes
`&lt;` back to `<`), calendar events, process names, Tailscale devices. With
`AutoText` they could restyle or disguise themselves (a network made to look
like another). Quickshell doesn't fetch remote images in rich text (checked
against a local listener), so this was spoofing, not a leak. New `Text`
items should set `PlainText` too; `NetworkStatus`'s `TextEdit` does.

### Long-running processes stop with the shell

Quickshell doesn't kill a `Process`'s child when the shell exits or is
killed, so every long-running one (`gdbus monitor`, `ip monitor link`,
`inotifywait -m`, `rfkill event`, `tailscale debug watch-ipn`, `nvidia-smi -lms`, the
calendar helper, the microphone monitor, the mono-meter helper) runs under
`setpriv --pdeathsig TERM --`: the kernel stops it when the bar dies.
Without it, every killed or crashed instance left its watchers behind (178
were found after a day of testing). Short commands don't need it.

### Shared controls

Controls used by more than one popup live in
[`widgets/utils/`](../widgets/utils). Use them rather than drawing new ones, so
every popup looks and behaves the same:

| Component | What it is | Main properties |
| --- | --- | --- |
| [`ActionButton`](../widgets/utils/ActionButton.qml) | Labelled button (`Style.controlHeight`: 44 px tablet, 30 desktop) | `text`, `primary` (accent fill), `danger` (red); signal `clicked` |
| [`Chip`](../widgets/utils/Chip.qml) | Selectable button for filters, sort orders, presets | `text`, `selected`, `textSize`, `idleColor` (use `#262626` on `#1c1c1c` cards); signal `clicked` |
| [`IconButton`](../widgets/utils/IconButton.qml) | Round, borderless glyph button | `text`, `textSize`; signal `clicked` |
| [`Toggle`](../widgets/utils/Toggle.qml) | On/off switch | `checked`; signal `toggled` (it doesn't flip `checked` itself) |
| [`InputField`](../widgets/utils/InputField.qml) | Text field (search, filter, name, form input); dimmed when disabled | everything from `TextField` |
| [`PasswordField`](../widgets/utils/PasswordField.qml) | `InputField` with hidden text and a show/hide eye | `revealed` |
| [`TabSwitcher`](../widgets/utils/TabSwitcher.qml) | Row of equal tabs for switching popup pages | `model: [{ value, label }]`, `current`; signal `activated(value)` |
| [`FillSlider`](../widgets/utils/FillSlider.qml) | Slider: thick, whole-track handle on the tablet (icon and label inside); slim track with a knob on the desktop (label to the right, no icon) | `icon`, `label`, `marker` (a value to tick, e.g. 100%), plus `Slider`'s |
| [`ClickArea`](../widgets/utils/ClickArea.qml) | `MouseArea` with the desktop's hover tint and pointer cursor | `tint`, plus `MouseArea`'s |

`utils/` also holds the bar's own plumbing: `BarPopupButton`, `OrganicPopUp`
and `PopupCloser` (above), and
[`BarSeparator`](../widgets/utils/BarSeparator.qml), the thin line between
groups on the bar's right side (see [bar-widgets.md](bar-widgets.md)).

Import them with `import "utils"` from `widgets/`, or `import "../utils"` from
its subfolders. `TabSwitcher` isn't called `TabBar` because that name is
taken by `QtQuick.Controls`; avoid Controls' names (`Switch`, `RoundButton`,
`TextField`, …) for new files here too.

Controls that only one widget uses stay as inline `component Foo: … { … }`
at the bottom of that file (e.g. Battery's `ProfileButton`, the stopwatch's
`RoundButton`, the timer's `HoldButton`, Wi-Fi's `LinkText`). Move one to
`utils/` once a second widget needs it.

Inside a `Repeater` delegate, size items from the container's `id`
(`(row.width - spacing) / 2`), not from `parent.width`. While a delegate is
being created its `parent` is briefly null, which logs a `TypeError`.
