pragma Singleton
import Quickshell
import Quickshell.Io
import QtQuick

// What differs between the machines this config runs on. The machine is
// picked by hostname, or by $CORIUM_HOST if set ("desktop" or "tablet");
// any unknown machine is treated as the tablet.
Singleton {
    id: root

    // Hostnames of desktop machines.
    readonly property var desktopHosts: ["base"]

    FileView {
        id: hostnameFile
        path: "/etc/hostname"
        blockLoading: true
    }

    readonly property string hostname: hostnameFile.text().trim()

    readonly property string kind: {
        const forced = Quickshell.env("CORIUM_HOST")
        if (forced === "desktop" || forced === "tablet")
            return forced
        return desktopHosts.includes(hostname) ? "desktop" : "tablet"
    }

    readonly property bool desktop: kind === "desktop"
    readonly property bool tablet: kind === "tablet"

    // Height of the bar, and of the strip popups leave free at the top.
    readonly property int barHeight: desktop ? 34 : 48

    // Padding either side of a bar button's content: dense on the desktop,
    // roomier for touch on the tablet.
    readonly property int buttonPadding: desktop ? 6 : 12

    // ---- Workspaces ----

    // The workspaces each monitor's bar shows: Hyprland's workspace rules give
    // the desktop's monitors 10 each (1-10 and 11-20).
    readonly property int workspaceCount: desktop ? 10 : 5

    function firstWorkspace(screenName: string): int {
        if (desktop && screenName === "DP-1")
            return 11
        return 1
    }

    // ---- The document browser (notebook launcher) ----

    // Where it starts.
    readonly property string documentsRoot: Quickshell.env("HOME") + (desktop ? "/Notes" : "/Notes/Notebooks")
    // Files it shows, as lowercase extensions without the dot.
    readonly property var documentExtensions: desktop ? ["pdf", "md"] : ["xopp", "pdf"]
    // The terminal Markdown notes are edited in (with nvim).
    readonly property string noteTerminal: "kitty"
    // No creating, editing, moving or trashing.
    readonly property bool documentsReadOnly: desktop
    // Show documents in plain folders (not only inside notebooks), and hide
    // folders and notebooks with no documents in them.
    readonly property bool documentsAnywhere: desktop
}
