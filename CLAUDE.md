# corium — notes for Claude Code

corium is a [Quickshell](https://quickshell.org) (QML) bar for Hyprland. This
file is what a session needs to work on it safely; **how the bar works is in
[`docs/`](docs/README.md)** (start there for any widget or service, and keep
those docs updated with every change).

## Two machines, one repo

The same checkout runs on two machines; `services/Host.qml` picks the layout
by hostname (`$CORIUM_HOST=desktop|tablet` overrides; unknown hosts are the
tablet).

| | Desktop | Tablet |
| --- | --- | --- |
| Input | mouse | touchscreen |
| Bar | `DesktopBar.qml`, 34 px, two monitors (HDMI-A-1, DP-1) | `TabletBar.qml`, 48 px, one screen |
| Popups | compact, hover highlights | touch-sized (≥ 44 px targets), no hover |

- **The tablet's look must not change by accident.** Gate desktop-only
  behaviour on `Host`/`Style` flags. Popup sizes come from
  `services/Style.qml`: on the tablet `Style.s(n)`, `w(n)`, `f(n)` return `n`
  exactly; on the desktop they shrink (0.72, 0.85, 0.83). Use the named sizes
  (`Style.controlHeight`, `rowHeight`, `radius`, …) or wrap literals in those
  helpers; use `ClickArea` (not `MouseArea`) for anything clickable in a
  popup. New tablet controls need ≥ 40–44 px. See
  [architecture.md](docs/architecture.md#touch-first-on-the-tablet-compact-on-the-desktop).
- The bar itself (not popups) is sized with `Host.barHeight` and
  `Host.buttonPadding`, already tuned per machine.
- **Working on the other machine:** ask the user how to connect to their
  devices; don't guess, and never write how (addresses, ports, hostnames,
  usernames, SSH options) into this repo or its docs. Verify host keys
  against the ones already known rather than accepting new ones. The other
  machine's checkout is at the same path and may have untracked files of the
  user's; leave them alone. The tablet has no `hostname` command (read
  `/etc/hostname`).
- Both are Arch Linux. Partial upgrades break things (installing one package
  can pull Qt modules newer than `qt6-base`: `undefined symbol …
  QObjectPrivate`). The fix is `sudo pacman -Syu`, which the user runs (it
  needs their password).

## Conventions that are easy to miss

- `Text` items set `textFormat: Text.PlainText` (outside strings such as
  Wi-Fi names, titles and notifications must not be rendered as HTML).
- Long-running child processes run under `setpriv --pdeathsig TERM --`
  (Quickshell leaves children running when it exits or is killed).
- Secrets never go on a command line (any process can read
  `/proc/<pid>/cmdline`): pass them on stdin or at a prompt. Data reaches
  `sh -c` scripts as positional arguments or environment variables, never
  by building the script string.
- See [architecture.md](docs/architecture.md#text-from-outside-the-bar-is-plain-text).

## Running, reloading, logs

- The live bar is started by Hyprland and **hot-reloads on every file save**.
  Edits take effect immediately on the user's screen; a broken file keeps the
  previous version running and logs the error. Check the live instance with
  `quickshell list --all` and `quickshell log -i <id>` (the log can be over
  100 MB: grep it, don't read it).
- Load-check both layouts after changes:
  `CORIUM_HOST=desktop timeout 7 quickshell -p .` and the same with `tablet`;
  grep the output for `ERROR|TypeError|ReferenceError|is not a type`.
- `git pull` can race the hot reload: Quickshell reloads mid-pull, before a
  new file exists (`X is not a type`), and stays on the old code. After a
  pull, force a clean reload (append a comment line to `shell.qml`, wait, then
  remove it) and check the log.
- Quickshell 0.3.2 warns it was built against an older Qt; that's expected.

## Testing without disturbing the user

- **Never test by editing the live config into a test state.** For screenshots
  or experiments, copy the config (`rsync -a --exclude .git`) to the scratch
  directory (or the tablet's `/tmp`), patch the copy (e.g. add an
  `IpcHandler` that sets `popupVisible`), run it as a second instance with
  `quickshell -p <copy>`, open the popup with `quickshell ipc --pid <pid> call
  …`, screenshot with `grim` (`-o DP-1` on the desktop), then kill it. Wait
  until `quickshell ipc --pid <pid> show` lists the target before calling.
  IPC on the long-running live instance didn't work. Files that use
  `QsWindow` need `import Quickshell`.
- Throwaway instances create their own state folder under
  `~/.local/state/quickshell/by-shell/<hash>/`; delete it afterwards (the
  real bar's folder holds `airplane.json`, `vpn.json`, …).
- Tablet "unchanged" can be checked by rendering a popup in tablet mode from
  `git archive HEAD` and from the working tree and pixel-diffing below the
  bar (live data like CPU and the clock differs).
- Singletons are created on first use, so a probe that first touches a
  service late sees it before it has connected or loaded files.
- Audio tests: use silent or very quiet files (`pw-play --volume 0`, a 0.2 %
  tone), never the real microphone through speakers. Undo anything you turn
  on (effects, monitor) and check nothing is left running.
- `pkill -f <pattern>` over SSH or in a shell can match its own command line
  and kill the session; match by `pgrep -x <name>` or a PID instead.
- Background jobs started over SSH die with the session: use `setsid -f`.
- Ask before deliberately crashing or restarting user services (EasyEffects
  carries all the desktop's audio). Restarts are a brief audio blip.

## Resource budget

The user cares about CPU and RAM. Measured on the desktop: the bar idles at
~0.45 % CPU and ~220 MB PSS; the audio popup open with meters ~2 %. Things
that redraw continuously (animations, per-sample meters) are the usual cost:
sample live values on a shared clock (`Sound.meterTick`, 20 Hz), only run
monitors/timers while the page is visible (`active` = `popupVisible &&
visible`), and measure before/after (`/proc/<pid>/stat` utime+stime over
10–20 s, `smaps_rollup` Pss). Don't let failing helpers respawn forever, and
don't fill the log (a warning per buffer or per retry is a bug).

## Audio (the most involved part)

`widgets/Audio.qml` + `widgets/audio/`, services `Sound` and `VoiceEffects`.
Details in [bar-widgets.md](docs/bar-widgets.md#audio) and
[services.md](docs/services.md#sound). Things that cost time to find:

- PipeWire node properties are only populated for tracked nodes
  (`PwObjectTracker`). Quickshell types EasyEffects' source and internal
  sources as `Untracked`. Apps record from `easyeffects_source`, not the mic.
- Quickshell's `PwNodePeakMonitor` can't measure mono app streams (logs
  "missing channels" per buffer); `LevelMeter` uses
  `helpers/peak/corium-peak` for those.
- Child processes aren't killed when Quickshell exits: long-running ones run
  under `setpriv --pdeathsig TERM`. Use one `Process` object per run when a
  process is restarted, or the old run's late `exited` is taken for the new
  one failing. Don't bind `running` to a condition whose `command` arrives
  later.
- **EasyEffects** (desktop: `pulseeffects.service` user unit, started with the
  graphical session; see
  [system-integration.md](docs/system-integration.md#easyeffects-service)) is
  driven over `$XDG_RUNTIME_DIR/EasyEffectsServer`. `get_property` replies
  with one line, `set_property`/`load_preset` reply nothing.
  - EasyEffects 8.3.3 segfaults if a pitch setting is written right after
    pitch's bypass is toggled (unlocked SoundTouch re-creation). Write values
    *before* un-bypassing, only bypass when turning off, and wait 300 ms
    after a toggle.
  - It only saves its settings on a clean exit; the bar keeps the voice
    effects' state (`voice-effects.json`) and restores it on connect.
  - A plugin answering on the socket doesn't mean it's in the chain; check
    `get_last_loaded_preset:input`.
  - Echo/Radio/Underwater need `lsp-plugins-lv2`, Reverb `calf` (optional
    deps of EasyEffects).
  - Moving apps between devices is undone by EasyEffects while it processes
    all outputs/inputs.

## User preferences

- Functionality first, but keep the log clean and the cost low.
- The bar shows icons, not numbers (e.g. no volume percentage).
- On the desktop the user wants a compact, "slick" look; the tablet stays
  touch-first.
- Report honestly what was and wasn't tested (especially on the tablet).

## The repo is public

Everything committed here is published. Never commit:

- IP addresses, ports, hostnames of the user's machines, SSH or Tailscale
  details, MAC addresses, Wi-Fi/VPN names or credentials;
- device serials and system-specific identifiers. PipeWire node names
  contain USB serials (`alsa_input.usb-<vendor>_<model>_<serial>-…`): use
  generic examples in docs and comments;
- emails, account names, or anything else about the user.

Before committing, grep the staged diff, e.g.
`git diff --cached | grep -nEi '([0-9]{1,3}\.){3}[0-9]{1,3}|[0-9a-f]{2}(:[0-9a-f]{2}){5}|alsa_(in|out)put\.usb'`,
and keep examples generic (`192.168.1.1`-style placeholders are fine). If
something sensitive was already pushed, tell the user; removing it needs a
history rewrite and force-push, which is their call.

## Git

- Remote `origin` on GitHub, default branch `main`, linear history. Work on a
  branch, then fast-forward `main` and push when the user asks to commit or
  push; delete the branch after.
- Commit messages: imperative summary line, a body explaining the why, and
  the attribution trailer the session asks for.
- Don't commit the user's untracked files (`nohup.out`, notes).
  `helpers/build/` is ignored.
- After pushing, the tablet needs `git pull` (and the clean reload above).
