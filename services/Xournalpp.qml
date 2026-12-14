pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtCore

// Opening volumes in Xournal++ and tracking its windows (tablet only).
// Everything else about notebooks is in Notebooks.qml.
Singleton {
    id: root

    // ---- Opening volumes ----
    //
    // The Hyprland hook puts every Xournal++ window on its own workspace,
    // named "doc:xournal-<pid>". The file a window shows is the one its
    // process was started with (/proc/<pid>/cmdline), unless the window title
    // now names another file (after Save As), which is taken to be in the same
    // folder.

    // path → HyprlandWorkspace, for every volume open in Xournal++.
    property var openFiles: ({})
    // path → time open() launched it, until its window appears.
    property var opening: ({})
    readonly property int openTimeout: 15000

    // A volume's window is showing: it appeared after open(), or open()
    // switched to it because it was already open.
    signal volumeShown(string path)
    // open() launched Xournal++ but no window appeared within openTimeout.
    signal openTimedOut(string path)

    // Opens `file` in Xournal++, or switches to its window if it's already
    // open. Calls made while it's still starting are ignored, so double taps
    // don't open it twice. Use Notebooks.open(), which also records it as
    // recent.
    function open(file) {
        const workspace = openFiles[file]
        if (workspace) {
            workspace.activate()
            volumeShown(file)
            return
        }
        if (opening[file] !== undefined)
            return
        opening = Object.assign({}, opening, { [file]: Date.now() })
        Quickshell.execDetached(["xournalpp", file])
    }

    function isOpen(path: string): bool {
        return openFiles[path] !== undefined
    }

    // Whether a volume inside `dir` (at any depth) is open.
    function hasOpenInside(dir: string): bool {
        return Object.keys(openFiles).some(path => path.startsWith(dir + "/"))
    }

    // The file a Xournal++ window shows, from the file it was started with
    // and its title ("*name.xopp - Xournal++", the * meaning unsaved changes).
    function documentPath(launchPath, title) {
        if (!launchPath)
            return ""
        const name = title.replace(/ - Xournal\+\+$/, "").replace(/^\*/, "")
        const launchName = launchPath.substring(launchPath.lastIndexOf("/") + 1)
        if (name === "" || name === launchName || !/\.(xopp|xoj|pdf)$/i.test(name))
            return launchPath
        return launchPath.substring(0, launchPath.lastIndexOf("/") + 1) + name
    }

    // The file Xournal++ process `pid` was started with, as an absolute path,
    // or "" if it was started without one.
    function readLaunchPath(pid, callback) {
        run_script("cd /proc/\"$1\" 2>/dev/null && readlink cwd && tr '\\0' '\\n' < cmdline",
                   ["sh", pid],
                   (exitCode, stdout, stderr) => {
                       const lines = stdout.split("\n").filter(line => line.length > 0)
                       // cwd, the executable, then its arguments.
                       const files = lines.slice(2).filter(arg => !arg.startsWith("-"))
                       if (exitCode !== 0 || files.length === 0) {
                           callback("")
                           return
                       }
                       const file = files[files.length - 1]
                       callback((file.startsWith("/") ? file : lines[0] + "/" + file).replace(/\/\.\//g, "/"))
                   })
    }

    function updateOpenFiles() {
        const files = {}
        for (let i = 0; i < documents.count; i++) {
            const document = documents.objectAt(i)
            if (document && document.path && !files[document.path])
                files[document.path] = document.modelData
        }
        openFiles = files

        let resolved = false
        const stillOpening = {}
        for (const path in opening) {
            if (files[path]) {
                resolved = true
                volumeShown(path)
            } else {
                stillOpening[path] = opening[path]
            }
        }
        if (resolved)
            opening = stillOpening
    }

    // One per Xournal++ window.
    Instantiator {
        id: documents

        model: ScriptModel {
            values: {
                const result = []
                for (const workspace of Hyprland.workspaces.values) {
                    if (workspace.name.startsWith("doc:"))
                        result.push(workspace)
                }
                return result
            }
            objectProp: "id"
        }

        delegate: QtObject {
            id: document

            required property var modelData

            readonly property string pid: (modelData.name.match(/(\d+)$/) ?? ["", ""])[1]
            readonly property string title: modelData.toplevels.values.length > 0
                                            ? modelData.toplevels.values[0].title
                                            : ""
            property string launchPath: ""
            readonly property string path: root.documentPath(launchPath, title)

            function readPath() {
                const pid = document.pid
                root.readLaunchPath(pid, (path) => {
                    // The window may have closed meanwhile.
                    if (document && pid === document.pid)
                        document.launchPath = path
                })
            }

            onPidChanged: readPath()
            onPathChanged: root.updateOpenFiles()
            Component.onCompleted: readPath()
        }

        onObjectAdded: root.updateOpenFiles()
        onObjectRemoved: root.updateOpenFiles()
    }

    // Gives up on windows that never appeared.
    Timer {
        interval: 1000
        repeat: true
        running: Object.keys(root.opening).length > 0

        onTriggered: {
            const now = Date.now()
            const stillOpening = {}
            const timedOut = []
            for (const path in root.opening) {
                if (now - root.opening[path] > root.openTimeout)
                    timedOut.push(path)
                else
                    stillOpening[path] = root.opening[path]
            }
            if (timedOut.length === 0)
                return
            root.opening = stillOpening
            for (const path of timedOut)
                root.openTimedOut(path)
        }
    }

    function run(command, callback) {
        // Parented to the service: an object without a parent can be garbage
        // collected while its process is still running, and then the callback
        // never fires (missing thumbnails and page counts). It destroys itself
        // once the process exits.
        let operation = runCommandProcess.createObject(root, { command: command })

        operation.finished.connect((exitCode, stdout, stderr) => {
            callback(exitCode, stdout, stderr)
        })

        operation.start()
    }


    function run_script(script, args, callback) {
        run([
                "sh",
                "-c",
                script,
                ...args
            ], callback)
    }

    Component {
        id: runCommandProcess

        Scope {
            id: operation

            property list<string> command

            signal finished(int exitCode, string stdout, string stderr)

            Process {
                id: process

                command: operation.command

                stdout: StdioCollector {
                    id: stdoutCollector
                }

                stderr: StdioCollector {
                    id: stderrCollector
                }

                onExited: function(exitCode, exitStatus) {
                    operation.finished(
                                exitCode,
                                stdoutCollector.text,
                                stderrCollector.text
                                )

                    operation.destroy()
                }
            }

            function start() {
                process.running = true
            }
        }
    }
}
