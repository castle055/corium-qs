pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

/**
 * Thunderbird, for the desktop's email button: whether it's running, whether
 * its scratchpad (the `special:email` workspace, where a Hyprland window rule
 * puts it) is showing, and how many messages are unread in the inboxes.
 *
 * - Running: a Thunderbird window exists (Hyprland toplevels).
 * - Shown: Hyprland's `activespecial` events, plus one `hyprctl monitors`
 *   read at startup.
 * - Unread: Thunderbird keeps each folder's unread count in the folder's
 *   summary file (INBOX.msf, Mork format) as the `numNewMsgs` column; the
 *   last value written wins. Those files are watched with inotifywait and
 *   reread (by a small Python script) only when Thunderbird writes one. It's
 *   as current as Thunderbird keeps the summaries, which it usually updates
 *   within a few minutes.
 *
 * Nothing is polled.
 */
Singleton {
    id: root

    readonly property string workspace: "special:email"

    readonly property bool running: Hyprland.toplevels.values.some(toplevel => {
        const appId = toplevel.wayland ? toplevel.wayland.appId : ""
        return appId.toLowerCase().includes("thunderbird")
    })

    // Monitor name → special workspace showing on it ("" for none).
    property var specials: ({})
    readonly property bool shown: Object.values(specials).includes(workspace)

    // Unread messages over all inboxes, and per account: [{ account, unread }].
    property int unread: 0
    property var accounts: []

    // The Thunderbird profile in use, or "".
    property string profileDir: ""

    // What the email button does on click, as the waybar module did: show or
    // hide Thunderbird's scratchpad, or start Thunderbird if it isn't running
    // (the window rule then puts it on the scratchpad).
    function toggle() {
        if (running)
            Hyprland.dispatch("hl.dsp.workspace.toggle_special(\"email\")")
        else
            Hyprland.dispatch("hl.dsp.exec_cmd(\"/usr/bin/thunderbird\")")
    }

    Connections {
        target: Hyprland

        function onRawEvent(event) {
            // "activespecial>>special:email,DP-1", or ">>,DP-1" when hidden.
            if (event.name !== "activespecial")
                return
            const comma = event.data.lastIndexOf(",")
            const next = Object.assign({}, root.specials)
            next[event.data.substring(comma + 1)] = event.data.substring(0, comma)
            root.specials = next
        }
    }

    Process {
        id: monitorsReader

        command: ["hyprctl", "monitors", "-j"]
        running: true

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const specials = {}
                    for (const monitor of JSON.parse(text))
                        specials[monitor.name] = monitor.specialWorkspace?.name ?? ""
                    root.specials = specials
                } catch (e) {}
            }
        }
    }

    // The default profile of this Thunderbird install (installs.ini), else
    // the one profiles.ini marks as default.
    Process {
        id: profileFinder

        command: ["sh", "-c",
                  "cd \"$HOME/.thunderbird\" 2>/dev/null || exit 1\n"
                  + "p=$(sed -n 's/^Default=//p' installs.ini 2>/dev/null | head -1)\n"
                  + "[ -n \"$p\" ] || p=$(awk -F= '/^Path=/{path=$2} /^Default=1/{print path; exit}' profiles.ini)\n"
                  + "[ -d \"$p\" ] && printf '%s/%s' \"$PWD\" \"$p\""]
        running: true

        stdout: StdioCollector {
            onStreamFinished: root.profileDir = text.trim()
        }
    }

    // On the next turn of the event loop, once the processes' commands have
    // picked up the new path.
    onProfileDirChanged: {
        if (profileDir)
            startWatching.restart()
    }

    Timer {
        id: startWatching
        interval: 0
        onTriggered: {
            counter.running = true
            watcher.running = true
        }
    }

    // Unread count of every account's INBOX.msf (not the "smart mailboxes"
    // unified inbox, which totals the others): the last value of the
    // numNewMsgs column (its id differs per file; values are hex, written
    // inline or as a reference to an atom defined earlier).
    Process {
        id: counter

        command: ["python3", "-I", "-c", `
import glob, json, os, re, sys
accounts = []
for path in sorted(glob.glob(os.path.join(sys.argv[1], "ImapMail", "*", "INBOX.msf"))
                   + glob.glob(os.path.join(sys.argv[1], "Mail", "*", "Inbox.msf"))):
    try:
        text = open(path, encoding="latin-1").read().replace("\\\\\\n", "")
    except OSError:
        continue
    column = re.findall(r"\\(([0-9A-Fa-f]+)=numNewMsgs\\)", text)
    unread = 0
    if column:
        cells = re.findall(r"\\(\\^" + column[-1] + r"([=^])([^)]*)\\)", text)
        if cells:
            kind, value = cells[-1]
            if kind == "^":
                atoms = re.findall(r"\\(" + value + r"=([^)]*)\\)", text)
                value = atoms[-1] if atoms else "0"
            try:
                unread = int(value, 16)
            except ValueError:
                pass
    account = os.path.basename(os.path.dirname(path))
    # The unified folders total the other inboxes.
    if account == "smart mailboxes":
        continue
    accounts.append({"account": account, "unread": unread})
print(json.dumps(accounts))
`, root.profileDir]

        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const accounts = JSON.parse(text)
                    root.accounts = accounts
                    root.unread = accounts.reduce((sum, account) => sum + account.unread, 0)
                } catch (e) {}
            }
        }
    }

    // Thunderbird writes summaries in bursts; count once per burst.
    Timer {
        id: recount
        interval: 1500
        onTriggered: {
            if (!counter.running)
                counter.running = true
            else
                restart()
        }
    }

    // Watches the account folders (not their files: Thunderbird may replace
    // them) for inbox summaries being written.
    Process {
        id: watcher

        // Long-running: setpriv stops it if the shell dies, which Quickshell doesn't do.
        command: ["setpriv", "--pdeathsig", "TERM", "--", "sh", "-c",
                  // Only folders that exist (a profile may have no Mail/).
                  "profile=$1; shift\n"
                  + "for d in \"$profile\"/ImapMail/*/ \"$profile\"/Mail/*/; do [ -d \"$d\" ] && set -- \"$@\" \"$d\"; done\n"
                  + "[ $# -gt 0 ] || exit 1\n"
                  + "exec inotifywait -m -q -e close_write,moved_to --format '%f' \"$@\" 2>/dev/null",
                  "sh", root.profileDir]

        stdout: SplitParser {
            onRead: (line) => {
                if (/^inbox\.msf$/i.test(line))
                    recount.restart()
            }
        }

        // inotifywait missing or the folders went away: try again later.
        onExited: rewatch.restart()
    }

    Timer {
        id: rewatch
        interval: 60000
        onTriggered: {
            watcher.running = true
            counter.running = true
        }
    }
}
