# System integration

Everything outside this repo the bar relies on. Use this when something
silently stops working after a system update or on a new machine.

## Programs called

| Program | Package (Arch) | Called from | What breaks without it |
| --- | --- | --- | --- |
| `quickshell` | quickshell | — | everything |
| Hyprland (via `Quickshell.Hyprland`), `hyprctl` | hyprland | Workspaces, OpenNotebooks, WindowList, Xournalpp, Thunderbird (`hyprctl monitors -j` once), Dunst (`hyprctl clients -j`) | workspaces, notebook tabs, window list, knowing which volumes are open, the email button, bringing up a notification's app |
| `date` | coreutils | widgets/Time.qml | bar clock |
| `cat`, `sh`, `test`, `mkdir`, `cp`, `mv`, `mktemp`, `stat`, `readlink`, `find`, `rm`, `xargs`, `tr`, `sed` | coreutils / findutils / sed | various | lots |
| `busctl` | systemd | Iwd | Wi-Fi state |
| `gdbus` | glib2 | Iwd | Wi-Fi actions and live updates |
| `iwctl` (and `iwd` running) | iwd | Iwd | connecting with a new password |
| `rfkill` | util-linux | Iwd, Rfkill | turning Wi-Fi on when soft-blocked, airplane mode |
| `ip` | iproute2 | Iwd, Vpn | Wi-Fi connection details (addresses, gateway), which VPNs are up |
| `resolvectl` | systemd | Iwd, Vpn | Wi-Fi and VPN connection details (DNS) |
| `pkexec` (+ the polkit rule from `helpers/vpn`, or a polkit agent) | polkit | Vpn | connecting and disconnecting VPNs |
| `corium-vpn`, installed to `/usr/local/bin` | `helpers/vpn/` (see [helpers/README.md](../helpers/README.md#corium-vpn)) | Vpn | connecting and disconnecting VPNs |
| `gpclient`, `gpauth` | globalprotect-openconnect | corium-vpn | GlobalProtect VPNs |
| `openconnect` | openconnect | corium-vpn | AnyConnect, Fortinet, … VPNs |
| `wg-quick` | wireguard-tools | corium-vpn | WireGuard VPNs |
| `tailscale` (and `tailscaled` running, you as its operator) | tailscale | Tailscale | the Tailscale card in the VPN tab and the bar's Tailscale icon (both hidden without it) |
| `wl-copy` | wl-clipboard | Tailscale | copying a device's address |
| BlueZ (via `Quickshell.Bluetooth`; `bluetooth.service` running) | bluez | BluetoothPage | Bluetooth tab |
| `pkexec` + a polkit agent (e.g. `hyprpolkitagent`) | polkit | Iwd | saving 802.1X networks |
| `openssl` | openssl | Iwd | 802.1X with a CA certificate file |
| `brightnessctl` | brightnessctl | Brightness | brightness |
| PipeWire (via `Quickshell.Services.Pipewire`) | pipewire | Audio | audio |
| `pactl` | libpulse (with pipewire-pulse running) | Sound | moving an app to another audio device |
| `pw-loopback` | pipewire-audio | Sound | the microphone monitor |
| EasyEffects (running, its local server `$XDG_RUNTIME_DIR/EasyEffectsServer`) | easyeffects (+ `lsp-plugins-lv2` for Echo, Radio and Underwater, `calf` for Reverb) | VoiceEffects | voice effects (hidden without it; tiles whose plugin package is missing are dimmed) |
| `setpriv` | util-linux | Sound, LevelMeter | stopping the microphone monitor and mono-stream meters if the shell dies |
| `python3`, `pw-record` | python, pipewire | LevelMeter (`helpers/peak/corium-peak`) | level meters for mono app streams |
| `pw-play` | pipewire | Timers | timer sound |
| `notify-send` + a notification daemon | libnotify | Timers | timer notifications |
| UPower (via `Quickshell.Services.UPower`) | upower | Battery | battery |
| power-profiles-daemon | power-profiles-daemon | Battery | power profile buttons |
| `systemctl`, `journalctl` | systemd | ServicesPage | services tab |
| `ps`, `kill` | procps-ng, util-linux | ProcessesPage | processes tab |
| `xournalpp`, `xournalpp-thumbnailer` | xournalpp | Xournalpp | notebooks |
| `ip` | iproute2 | Network (desktop) | interfaces, addresses, counters, default route |
| `nvidia-smi` | nvidia-utils | Sensors (desktop) | GPU temperature, load, power, fan, memory |
| `kitty`, `nvim` | kitty, neovim | Notebooks (desktop) | editing Markdown notes (floating window via `hl.dsp.exec_cmd`) |
| `dunst`, `dunstctl`, `gdbus` | dunst, glib2 | Dunst | notification history, do-not-disturb, change events |
| `thunderbird`, `python3`, `inotifywait` | thunderbird, python, inotify-tools | Thunderbird (desktop) | email button, unread count from the profile's folder summaries |
| `mmdc`, a Chrome/Chromium | mermaid-cli, google-chrome | Notebooks (desktop) | drawing Mermaid diagrams in note previews (optional) |
| MPRIS players (D-Bus) | — | Media (desktop) | what's playing, playback control |
| `grep`, `find` | grep, findutils | Notebooks | searching note text, resolving `[[links]]` and image embeds |
| `pdftoppm`, `pdfinfo` | poppler | Notebooks | PDF thumbnails / page counts / "Use this title" |
| `gio` | glib2 | Notebooks | moving notebooks, folders and volumes to the trash |
| `xdg-open` | xdg-utils | Notebooks | "Show in files" in the notebook editors; opening PDFs on the desktop (in the default viewer, e.g. Zathura) |
| `gzip`, `xmllint` | gzip, libxml2 | Notebooks | `.xopp` page counts |
| `pkill` + a running `wvkbd-deskintl` | procps-ng, wvkbd | OnScreenKeyboardToggle | OSK toggle |
| `screenshot` | personal script, `~/.local/bin/scripts/screenshot` | ScreenshotTool | screenshot button |
| `corium-calendar` | built from `helpers/` | CalendarEvents | calendar events |
| Akonadi + KOrganizer | akonadi, korganizer | corium-calendar | calendar events |
| A Nerd Font | e.g. ttf-nerd-fonts-symbols | everywhere | icons show as boxes |

Desktop entries, tray items (StatusNotifierItem), and Hyprland
workspace data come from Quickshell's built-in integrations.

## Files read

| Path | By | Why |
| --- | --- | --- |
| `~/Notes/Notebooks/**` | notebook components | notebooks, `notebook.json`, volumes |
| `~/Notes/**/*.pdf`, `*.md`, images | notebook components (desktop) | the PDF and note browser, embedded images |
| `/etc/hostname` | Host | which bar layout to use |
| `~/.thunderbird/installs.ini`, `profiles.ini`, `<profile>/ImapMail/*/INBOX.msf` | Thunderbird (desktop) | the profile in use, unread counts (read only) |
| `/sys/class/net/*`, `/etc/resolv.conf` | Network (desktop) | interface type and speed, nameservers |
| `/sys/class/hwmon/*` | Sensors (desktop) | temperatures (needs `k10temp` loaded on AMD CPUs) |
| `~/.local/share/quickshell/corium/notebook-templates/*.xopp` | Notebooks | global templates (`default.xopp` is the fallback) |
| `/proc/stat`, `/proc/meminfo` | SystemStats | CPU / memory / swap |
| `/proc/<pid>/stat`, `/proc/<pid>/cmdline` | ProcessesPage | process list |
| `/proc/<pid>/cmdline`, `/proc/<pid>/cwd` | Xournalpp | which file each Xournal++ window has open |
| `~/.config/systemd/user/*.service` | ServicesPage | "My services" grouping |
| `~/.config/korganizerrc` | corium-calendar | which calendars are ticked |
| `/etc/ssl/certs/ca-certificates.crt` | Iwd | system CA bundle for 802.1X |
| `/usr/share/sounds/freedesktop/stereo/alarm-clock-elapsed.oga` | Timers | alarm sound |
| `/etc/wireguard/<name>.conf` | corium-vpn (`wg-quick`, as root) | WireGuard VPN configs |

## Files written

| Path | By |
| --- | --- |
| `~/.local/state/quickshell/by-shell/<hash>/launcher.json` | LauncherState |
| `~/.local/state/quickshell/by-shell/<hash>/timers.json` | Timers |
| `~/.local/state/quickshell/by-shell/<hash>/stopwatch.json` | Stopwatch |
| `~/.local/state/quickshell/by-shell/<hash>/airplane.json` | Rfkill (radios to turn back on after airplane mode) |
| `~/.local/state/quickshell/by-shell/<hash>/notebooks.json` | Notebooks (recently opened volumes) |
| `~/.local/state/quickshell/by-shell/<hash>/vpn.json` | Vpn (VPN profiles, no passwords) |
| `/run/corium-vpn/<ifname>.{lock,log,pid}` | corium-vpn (as root) |
| `~/.cache/quickshell/corium/mermaid/*.png` | Notebooks (rendered diagrams) |
| `~/.cache/quickshell/corium/notebook-thumbnails/*.png` | Notebooks |
| `~/.cache/quickshell/corium/ca-<ssidhex>.pem` | Iwd (staging) |
| `/var/lib/iwd/<ssid>.8021x`, `/var/lib/iwd/certs/<ssidhex>.pem` | Iwd via pkexec |
| New `NN_Untitled.xopp` files in notebook folders | Notebooks |

## EasyEffects service

Voice effects need EasyEffects running in the background. Both machines run
it as a systemd user unit started with the graphical session
(`~/.config/systemd/user/pulseeffects.service`, enabled with
`systemctl --user enable --now pulseeffects`; Hyprland's
`hyprland-session.target` brings up `graphical-session.target`):

```ini
[Unit]
Description=EasyEffects audio effects, with the graphical session
PartOf=graphical-session.target
After=graphical-session.target
StartLimitIntervalSec=120
StartLimitBurst=5

[Service]
Type=simple
ExecStart=/usr/bin/easyeffects --service-mode
Restart=always
RestartSec=3
TimeoutStartSec=0

[Install]
WantedBy=graphical-session.target
```

It used to be `WantedBy=basic.target`, which started it before the session:
EasyEffects needs a display even in service mode, so it aborted ("no Qt
platform plugin") and only came up on systemd's restart 30 s later. The 3 s
restart keeps a crash short (the bar restores the effects when it
reconnects), and the start limit stops a crash loop such as the one a
partial upgrade caused on the tablet (`qt6-quick3d` newer than `qt6-base`:
`undefined symbol … QObjectPrivate`; fixed by `pacman -Syu`).

## Hyprland config coupling

These live in `~/.config/hypr/hyprland.lua`, not here, but the bar depends on
them:

- **Autostart:** `hl.exec_cmd("quickshell -c corium")` on `hyprland.start`.
- **Virtual mouse:** `helpers/build/pointer/corium-pointer`, also started on
  `hyprland.start`. Without it, the stylus can't press anything outside the
  surface it was on while the keyboard dock is detached. See
  [helpers/README.md](../helpers/README.md#corium-pointer).
- **Notebook workspaces:** the `window.open` hook that moves each Xournal++
  window to `name:doc:xournal-<pid>`. Without it, the open-notebooks tabs stay
  empty, and the launcher can't tell which volumes are open: opening one again
  starts a second window, and every open ends in the "hasn't opened" message
  instead of closing the popup. See [notebooks.md](notebooks.md#open-notebook-tabs).
- **Email scratchpad:** a window rule that puts Thunderbird on the
  `special:email` workspace. Without it the email button toggles an empty
  scratchpad. See [bar-widgets.md](bar-widgets.md#email-desktop).
- **Blur rule for the `launcher` layer namespace.** This was for the old
  `LauncherWindow.qml` (since deleted). The current popups (`OrganicPopUp`) don't set a
  namespace, so the rule doesn't match anything now.

The bar also sends Hyprland dispatches in the Lua-config syntax
(`hl.dsp.focus({ workspace = N })`,
`hl.dsp.window.close({ window = "address:0x…" })`).

## Hardcoded assumptions

- Everything that differs per machine is in `services/Host.qml`: the desktop's
  hostname (`base`), the notebook root (`~/Notes/Notebooks` on the tablet,
  `~/Notes` on the desktop), the bar height, and the workspaces each bar shows
  (1–5 on the tablet; on the desktop 1–10 on HDMI-A-1 and 11–20 on DP-1,
  matching the Hyprland workspace rules).
- Audio outputs with "DisplayPort" in their description are hidden
  (`services/Sound.qml`).
- EasyEffects with "Process all outputs/inputs" on (its default, and the
  desktop's setup) moves every app back to its own sink and source, so moving
  an app to another device from the Audio popup is undone at once; the popup
  says so when EasyEffects' sink exists.
- Calendar weeks start on Monday via `en_GB` locale (`widgets/Clock.qml`).
- 100 clock ticks/s and 4 KiB pages (`widgets/sysmon/ProcessesPage.qml`).
- `.qmlls.ini` has a machine-specific `buildDir` under
  `/run/user/1000/quickshell/vfs/<hash>`; it's for the language server only.
