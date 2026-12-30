**(Before all the stuff that Claude generated for me, I want to say that I started this project out of necessity. I needed a status bar for a tablet device and I did not have the time to spend developing it. So I decided to role-play "project manager" and get it done in about 3 hours rather than spending 3 weeks learning QML and any libraries/APIs involved. This repo is public in case somebody finds it useful, but honestly, I take no pride in whatever is in it. It works on my machine, it does the job, to me that's what matters right now. It took ten times less time than it would have had I developed it myself. It's not critical software nor am I making any guarantees, so don't judge me.)**

# corium

My [Quickshell](https://quickshell.org) bar for Hyprland, set up for a touchscreen
laptop that I mostly use for taking handwritten notes in Xournal++, and for my
desktop PC.

## AI disclosure

**I did not write most of this code. An AI coding assistant did (mainly Claude,
through Claude Code).** I said what I wanted, read and tested the result, and
asked for changes until it worked. Some of the code was never written by hand at
all, including the C++ helper in `helpers/`.

I'm saying this upfront because I have other projects that I do write myself,
and I don't want this one mixed up with them. Don't use this repo to judge what
I can do as a programmer, good or bad.

I made this bar because I needed one that worked on my machine, not because I
wanted to work on a bar. It isn't meant to be polished, general-purpose or
maintained for other people.

## What's in the bar

From left to right:

- **Notebook launcher**: browses a folder of Xournal++ notebooks, with
  thumbnails, and opens them.
- **App launcher**: desktop entries, with search, favourites and recent apps.
- **Workspaces**: Hyprland workspaces.
- **Open notebooks**: notebooks open in Xournal++, each kept in its own
  `doc:` special workspace.
- **Screenshot** and **on-screen keyboard** toggle buttons.
- **System tray**.
- **Connectivity**: Wi-Fi (network list, connecting including 802.1X/eduroam,
  connection details) through iwd, Bluetooth devices through BlueZ, VPNs
  (GlobalProtect, OpenConnect-supported VPNs such as AnyConnect, WireGuard,
  and Tailscale with its exit nodes and devices, with a small bar icon while
  it's on), and an airplane mode toggle.
- **Brightness**, **audio** and **battery**. Audio has output and input
  devices, per-app volume, level meters, a microphone monitor and voice
  effects for calls (through EasyEffects).
- **System monitor**: CPU, memory and swap bars, with graphs, a process list
  and a page for managing `systemd --user` services.
- **Notifications**: dunst's history, with do-not-disturb.
- **Clock**: popup with a calendar showing KOrganizer events, timers and a stopwatch.

Popups have large controls for touch on the tablet, and a compact style with
hover highlights on the desktop.

### On the desktop

The desktop gets its own, slimmer layout (`widgets/DesktopBar.qml`): the
notebook launcher becomes a read-only browser for the PDFs and Markdown notes
anywhere under `~/Notes` (PDFs open in the default viewer; notes are previewed
in the popup, Mermaid diagrams included, edited in nvim in a floating kitty, and
searched by their text); a media widget shows what's playing; an envelope
shows or hides Thunderbird's scratchpad (or starts it) with an unread count;
a bell next to the clock opens dunst's notification history (with do-not-disturb), and dunst
itself is styled to match; the open-notebook tabs are
replaced by tabs for the windows on the monitor's workspace; each monitor's
bar shows its own 10 workspaces (numbered 1–10 on both monitors); a network
popup (wired details, and the same VPN tab as the tablet) and a temperatures
popup (CPU, GPU, drives) take the place of
connectivity, brightness and battery; and there's no on-screen keyboard or
screenshot button. The machine is chosen by hostname in
`services/Host.qml` (override with `CORIUM_HOST=desktop` or `tablet`).

## Requirements

It assumes an Arch-like system running Hyprland, and calls a number of programs
directly:

- Quickshell, and Hyprland with its Lua config (the bar sends `hl.dsp.*`
  dispatches)
- coreutils, findutils, util-linux and procps-ng (`sh`, `cat`, `ps`, `kill`,
  `pkill`, ...)
- Wi-Fi: iwd, `busctl` (systemd), `gdbus` (glib2), `iwctl`, `rfkill`; for
  802.1X/eduroam also `pkexec` with a running polkit agent (e.g.
  `hyprpolkitagent`) and `openssl`; `ip` (iproute2) and `resolvectl` for the
  connection details
- Bluetooth: BlueZ (`bluez`, with `bluetooth.service` running)
- VPN: the `corium-vpn` helper installed as root (see
  [helpers/README.md](helpers/README.md#corium-vpn)), `pkexec`, and whichever
  of `globalprotect-openconnect`, `openconnect` and
  `wireguard-tools` your VPNs need
- Tailscale (optional): `tailscale` with `tailscaled` running, set up once with
  `sudo tailscale set --operator=$USER`; `wl-clipboard` for copying addresses
- `brightnessctl`
- PipeWire (audio, and `pw-play` for the timer alarm)
- UPower (battery) and power-profiles-daemon (power profile buttons)
- `notify-send` and a notification daemon (timer notifications)
- systemd: `systemctl` and `journalctl` (services page)
- Xournal++ including `xournalpp-thumbnailer`, poppler (`pdftoppm`, `pdfinfo`),
  `gzip` and `xmllint` (libxml2) for the notebooks
- `wvkbd` (`wvkbd-deskintl`), already running, for the on-screen keyboard
- A `screenshot` command on your `PATH` (my own script, not included)
- A Nerd Font for the icons
- For the calendar: KOrganizer/Akonadi and the `corium-calendar` helper (see below)

The full list of programs and files it uses is in
[`docs/system-integration.md`](docs/system-integration.md).

Some things are hardcoded for my setup, e.g. the notebook folder is
`~/Notes/Notebooks`, the desktop's hostname and its monitors' names; they're
in `services/Host.qml`. The open-notebook tabs
also rely on a rule in my Hyprland config that moves every Xournal++ window to
its own `doc:` workspace (see [`docs/notebooks.md`](docs/notebooks.md)).

## Running it

Put the repo in `~/.config/quickshell/corium` and run:

```sh
quickshell -c corium
```

The calendar events come from a small native helper that has to be built
first. Building it and what it does are described in
[`helpers/README.md`](helpers/README.md). The rest of the bar works without it.

## Layout

```
shell.qml        entry point
widgets/         the bars (TabletBar, DesktopBar) and everything in them (popups, pages, small shared controls)
services/        singletons that hold state or talk to the system (host, iwd, timers, notebooks, ...)
helpers/         native helper programs (currently just corium-calendar)
docs/            documentation
```

## Documentation

How it all works, for when something needs changing, is in [`docs/`](docs/README.md):

- [Architecture](docs/architecture.md): how the bar, popups and services fit together
- [Bar widgets](docs/bar-widgets.md): each item in the bar and its popup
- [Services](docs/services.md): the singletons in `services/`
- [Notebooks](docs/notebooks.md): notebook folders, templates, thumbnails and tabs
- [Connectivity](docs/connectivity.md): Wi-Fi through iwd (including 802.1X/eduroam), Bluetooth, VPNs, airplane mode
- [Calendar](docs/calendar.md): the `corium-calendar` helper and its protocol
- [System integration](docs/system-integration.md): external programs, files and Hyprland config it depends on
- [Development](docs/development.md): running, debugging, adding widgets, known rough edges

## License

Copyright 2026 Victor Castillo

Licensed under the [Apache License, Version 2.0](LICENSE.md). You may not use
this project except in compliance with the License. Unless required by
applicable law or agreed to in writing, it is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
License for the specific language governing permissions and limitations.
