# Native helpers

Small native programs the Quickshell config runs for things QML can't do on
its own. Each helper lives in its own folder; this top-level CMake project
builds all of them.

| Helper | What it does | Used by |
| --- | --- | --- |
| [`calendar/`](calendar) (`corium-calendar`) | Reads KOrganizer's events from Akonadi | `services/CalendarEvents.qml` |
| [`vpn/`](vpn) (`corium-vpn`) | Starts and stops VPN tunnels as root | `services/Vpn.qml` |
| [`pointer/`](pointer) (`corium-pointer`) | Keeps an idle virtual mouse plugged in so the stylus works without the keyboard dock | `~/.config/hypr/hyprland.lua` |

## Building

`corium-vpn` is a shell script and isn't built; see [below](#corium-vpn) for
installing it. The rest:

Needs CMake ≥ 3.30, a C++26 compiler, Qt 6 and, for the calendar helper,
`kcalendarcore`, `akonadi`, `akonadi-calendar` and `extra-cmake-modules`.

```sh
cmake -S helpers -B helpers/build -G Ninja
cmake --build helpers/build
ctest --test-dir helpers/build --output-on-failure
```

The QML expects the binaries in `helpers/build/`, so build there. A running
`corium-calendar` keeps using the old binary until it restarts (reloading the
Quickshell config is enough).

## corium-calendar

```sh
corium-calendar list 2026-10-01 2026-10-31   # print the events once, as JSON
corium-calendar serve                         # long-running mode used by Quickshell
```

`serve` reads one JSON request per line on stdin and writes one JSON message
per line on stdout; the protocol is documented in
[`calendar/src/protocol.h`](calendar/src/protocol.h). It only shows calendars
that are ticked in KOrganizer and reloads by itself when events, calendars or
that selection change.

The Akonadi-independent parts (expanding recurrences, the protocol, reading
KOrganizer's calendar selection) are in the `calendar_core` library and
covered by the tests in `calendar/tests/`.

## corium-vpn

Brings VPN tunnels up and down for the VPN tab of the connectivity popup:
GlobalProtect through `gpclient`, other SSL VPNs (AnyConnect, Fortinet, …)
through `openconnect`, and WireGuard through `wg-quick`. It needs root, so
the bar runs it through `pkexec`. That makes it a way into root, so it has
to be installed somewhere only root can change, and it only takes the options
the bar uses (see the comment at the top of the script).

```sh
sudo install -m 755 -o root -g root helpers/vpn/corium-vpn /usr/local/bin/corium-vpn
# Optional: connect without a password prompt (wheel users at the machine only).
sudo install -m 644 -o root -g root helpers/vpn/50-corium-vpn.rules /etc/polkit-1/rules.d/
```

Without the polkit rule, every connect and disconnect asks for your password,
which needs a polkit agent (e.g. `hyprpolkitagent`) running. Reinstall the
script after changing it here: the bar always runs the installed copy.

```sh
corium-vpn up globalprotect vpn0 vpn.example.edu [--gateway HOST] [--user NAME] [--as-gateway] [--hip]
corium-vpn up openconnect vpn1 anyconnect vpn.example.com --user NAME   # password on stdin
corium-vpn up wireguard wg0        # uses /etc/wireguard/wg0.conf
corium-vpn down globalprotect vpn0
```

`up` returns once the tunnel is up and leaves it running. GlobalProtect sign-in
opens in your default browser; its log is `/run/corium-vpn/<ifname>.log`.

## corium-pointer

Works around a Hyprland behaviour: the stylus goes to whichever surface has
pointer focus, but Hyprland only moves pointer focus while the seat has a
mouse. On this tablet the only mice are the keyboard dock's touchpad and
mouse, so with the dock detached the stylus gets stuck on one surface. It can
still draw there, but it can't press buttons anywhere else (the bar, app
toolbars, menus). Touch has its own focus and isn't affected.

`corium-pointer` creates a virtual two-button mouse ("Corium virtual
pointer") through `/dev/uinput` and then just waits; it never moves or
clicks. With it present, Hyprland always has a mouse. Hyprland starts it on
`hyprland.start` (see `~/.config/hypr/hyprland.lua`), and only one copy runs
at a time. It needs write access to `/dev/uinput`, which this rule gives the
user at the machine:

```sh
sudo install -m 644 -o root -g root helpers/pointer/70-corium-uinput.rules /etc/udev/rules.d/
sudo udevadm control --reload && sudo udevadm trigger --name-match=uinput
```

(Steam's udev rule happens to grant the same access, but that disappears if
Steam is uninstalled.) Delete this helper once Hyprland stops tying stylus
focus to having a mouse.

## corium-peak

[`peak/corium-peak`](peak/corium-peak) — a Python script (no build step)
that prints an audio node's peak level 20 times a second, one number per
line: `corium-peak <object.serial>`. The Audio popup's level meters use it
for mono app streams, which Quickshell's `PwNodePeakMonitor` can't measure.
It needs `python3` and `pw-record`. See
[docs/bar-widgets.md](../docs/bar-widgets.md#audio).
