pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtCore

Singleton {
    id: root

    readonly property string thumbnailDir: Quickshell.env("HOME") +
                                           "/.cache/quickshell/corium/notebook-thumbnails/"

    readonly property string templateDir: (StandardPaths.writableLocation(StandardPaths.AppDataLocation) + "/corium/notebook-templates/").substring(7)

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
    // don't open it twice.
    function open(file) {
        recordRecent(file)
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

    // ---- Recently opened volumes ----

    readonly property int recentCount: 8

    // Paths, most recently opened first. The source of truth is this plain
    // array, written through to the state file: within one handler, reading
    // a JsonAdapter list right after assigning it can return a stale or even
    // garbled value, so read-modify-write on the adapter loses entries when
    // changes are chained (a move, then a refresh).
    property var recents: []
    // The first recentCount recents that still exist: [{ path, modified }].
    // Refreshed by refreshRecents().
    property var recentVolumes: []

    FileView {
        id: stateFile

        path: Quickshell.statePath("notebooks.json")

        adapter: JsonAdapter {
            property list<string> recents: []
        }

        onAdapterUpdated: writeAdapter()

        onLoaded: {
            // Anything recorded before the file finished loading comes first.
            const saved = Array.from(stateFile.adapter.recents)
            root.recents = [...root.recents, ...saved.filter(path => !root.recents.includes(path))]
            root.refreshRecents()
        }

        onLoadFailed: function(error) {
            if (error === FileViewError.FileNotFound)
                writeAdapter()
            else
                console.warn("Could not load notebook state:", error)
        }

        onSaveFailed: function(error) {
            console.warn("Could not save notebook state:", error)
        }
    }

    function setRecents(paths) {
        recents = paths
        stateFile.adapter.recents = paths
    }

    function recordRecent(path) {
        setRecents([path, ...recents.filter(recent => recent !== path)].slice(0, 40))
    }

    // Forgets recents whose file is gone, and rereads the others' modification
    // times (for their thumbnails).
    function refreshRecents() {
        const paths = recents.slice()
        if (paths.length === 0) {
            recentVolumes = []
            return
        }
        run_script("for f; do [ -f \"$f\" ] && printf '%s\\t%s\\n' \"$(stat -c %Y -- \"$f\")\" \"$f\"; done",
                   ["sh", ...paths],
                   (exitCode, stdout, stderr) => {
                       const modified = new Map()
                       for (const line of stdout.split("\n")) {
                           const tab = line.indexOf("\t")
                           if (tab > 0)
                               modified.set(line.substring(tab + 1), new Date(parseInt(line.substring(0, tab), 10) * 1000))
                       }
                       const missing = paths.filter(path => !modified.has(path))
                       if (missing.length > 0)
                           setRecents(recents.filter(path => !missing.includes(path)))
                       recentVolumes = recents.filter(path => modified.has(path))
                           .slice(0, recentCount)
                           .map(path => ({ path: path, modified: modified.get(path) }))
                   })
    }

    // `path` after `from` was moved to `to` (`from` may be a folder).
    function movedPath(path, from, to) {
        if (path === from)
            return to
        return path.startsWith(from + "/") ? to + path.substring(from.length) : path
    }

    function moveRecents(from, to) {
        setRecents(recents.map(path => movedPath(path, from, to)))
        recentVolumes = recentVolumes.map(volume => ({ path: movedPath(volume.path, from, to), modified: volume.modified }))
    }

    function forgetRecents(gone) {
        const kept = path => path !== gone && !path.startsWith(gone + "/")
        setRecents(recents.filter(kept))
        recentVolumes = recentVolumes.filter(volume => kept(volume.path))
    }

    // ---- Names and order ----

    // "03_Boundary_Layers.xopp" → { number: "03", title: "Boundary Layers", extension: ".xopp" }.
    // A number is two or three digits followed by "_" (or nothing): longer
    // runs of digits ("2019_exam.pdf", "940467_….pdf") are part of the title.
    function parseVolumeName(fileName: string): var {
        const dot = fileName.lastIndexOf(".")
        const base = dot > 0 ? fileName.substring(0, dot) : fileName
        const match = base.match(/^(\d{2,3})(?:_(.*))?$/)
        const title = (match ? (match[2] ?? "") : base).replace(/_/g, " ").trim()
        return {
            number: match ? match[1] : "",
            title: title.length > 0 ? title : base,
            extension: dot > 0 ? fileName.substring(dot) : ""
        }
    }

    // The reverse of parseVolumeName: spaces are saved as underscores.
    function volumeFileName(number: string, title: string, extension: string): string {
        return (number ? number + "_" : "") + title.trim().replace(/ +/g, "_") + extension
    }

    // One more than the highest volume number among `fileNames` (0 if none).
    function nextVolumeNumber(fileNames) {
        let next = 0
        for (const fileName of fileNames) {
            const number = parseVolumeName(fileName).number
            if (number)
                next = Math.max(next, parseInt(number, 10) + 1)
        }
        return next
    }

    // Two digits, or three past 99 (natural sorting keeps 100 after 99).
    function formatVolumeNumber(number) {
        return String(number).padStart(2, "0")
    }

    // Orders names the way people expect: ignoring case, and comparing runs
    // of digits as numbers ("Lecture 2" before "Lecture 10"). Quickshell's
    // localeCompare ignores its options argument, so this does it by hand.
    function naturalCompare(a, b) {
        const x = a.toLowerCase().match(/\d+|\D+/g) ?? []
        const y = b.toLowerCase().match(/\d+|\D+/g) ?? []
        for (let i = 0; i < Math.min(x.length, y.length); i++) {
            if (x[i] === y[i])
                continue
            if (/^\d/.test(x[i]) && /^\d/.test(y[i])) {
                // Compared as strings without leading zeros, so long digit
                // runs (IDs) don't lose precision.
                const p = x[i].replace(/^0+(?=\d)/, "")
                const q = y[i].replace(/^0+(?=\d)/, "")
                if (p.length !== q.length)
                    return p.length - q.length
                if (p !== q)
                    return p < q ? -1 : 1
                continue
            }
            return x[i].localeCompare(y[i])
        }
        return x.length - y.length
    }

    // A minute-by-minute clock, so relativeTime() bindings stay current.
    property date now: new Date()

    Timer {
        interval: 60000
        repeat: true
        running: true
        onTriggered: root.now = new Date()
    }

    // "just now", "5 min ago", "3 h ago", "yesterday", "4 days ago", "12 Oct".
    function relativeTime(date) {
        const seconds = (root.now - date) / 1000
        if (seconds < 60)
            return "just now"
        if (seconds < 3600)
            return Math.floor(seconds / 60) + " min ago"
        const today = new Date(root.now.getFullYear(), root.now.getMonth(), root.now.getDate())
        if (date >= today)
            return Math.floor(seconds / 3600) + " h ago"
        const days = Math.ceil((today - date) / 86400000)
        if (days <= 1)
            return "yesterday"
        if (days < 7)
            return days + " days ago"
        return Qt.formatDate(date, date.getFullYear() === root.now.getFullYear() ? "d MMM" : "d MMM yyyy")
    }

    // ---- Templates ----

    // Copies a template to `notebook/volumeName` and opens it once the copy is
    // complete. `callback`, if given, gets an error message or "".
    function createNewVolume(notebook: string, volumeName: string, template: string, callback) {
        lookupTemplate(notebook, template, (templatePath) => {
            const newVolumePath = notebook + "/" + volumeName
            if (!templatePath) {
                const problem = "There's no template to start from. Put a default.xopp in "
                                + templateDir.replace(Quickshell.env("HOME"), "~") + "."
                console.warn(`Could not create volume ${newVolumePath}: ${problem}`)
                if (callback)
                    callback(problem)
                return
            }
            copy(templatePath, newVolumePath, (problem) => {
                if (problem) {
                    console.warn(`Could not create volume ${newVolumePath}: ${problem}`)
                } else {
                    open(newVolumePath)
                }
                if (callback)
                    callback(problem)
            })
        })
    }

    // `template` is a name relative to a templates folder, e.g. "College/Theory";
    // a trailing ".xopp" is accepted too. Calls back with "" if not even the
    // default template exists.
    function lookupTemplate(notebookPath: string, template: string, callback) {
        template = template.replace(/\.xopp$/i, "") || "default"
        const candidates = [notebookPath + "/.templates/" + template + ".xopp",
                            templateDir + template + ".xopp",
                            getDefaultTemplate()]
        run_script("for f; do [ -f \"$f\" ] && { printf '%s' \"$f\"; exit 0; }; done; exit 1",
                   ["sh", ...candidates],
                   (exitCode, stdout, stderr) => callback(exitCode === 0 ? stdout : ""))
    }

    function getDefaultTemplate() {
        return templateDir + "default.xopp"
    }

    // Template names (like "College/Theory") found in `dirs`, sorted, without duplicates.
    function listTemplates(dirs, callback) {
        run_script("for dir in \"$@\"; do [ -d \"$dir\" ] && (cd \"$dir\" && find . -type f -name '*.xopp'); done",
                   ["sh", ...dirs],
                   (exitCode, stdout, stderr) => {
                       const names = stdout.split("\n")
                           .filter(line => line.length > 0)
                           .map(line => line.replace(/^\.\//, "").replace(/\.xopp$/, ""))
                       callback([...new Set(names)].sort(naturalCompare))
                   })
    }

    // ---- Managing notebooks, folders and volumes ----
    //
    // Callbacks get an error message to show, or "" on success. Nothing here
    // overwrites an existing file or folder.

    function finish(callback) {
        return (exitCode, stdout, stderr) => {
            callback(exitCode === 0 ? "" : (stderr.trim() || "Failed with exit code " + exitCode))
        }
    }

    // Why `name` can't be used as a file or folder name, or "" if it can.
    function nameError(name: string): string {
        if (name.length === 0)
            return "The name can't be empty."
        if (name.includes("/"))
            return "The name can't contain “/”."
        if (name.startsWith("."))
            return "The name can't start with a dot (it would be hidden)."
        return ""
    }

    // Moves or renames `from` to `to`.
    function move(from: string, to: string, callback) {
        run_script("[ -e \"$2\" ] && { echo \"“${2##*/}” already exists there.\" >&2; exit 1; }; mv -- \"$1\" \"$2\"",
                   ["sh", from, to],
                   finish((problem) => {
                       if (!problem)
                           moveRecents(from, to)
                       callback(problem)
                   }))
    }

    function copy(from: string, to: string, callback) {
        run_script("[ -e \"$2\" ] && { echo \"“${2##*/}” already exists there.\" >&2; exit 1; }; cp -- \"$1\" \"$2\"",
                   ["sh", from, to], finish(callback))
    }

    // Moves to the desktop trash, so it can be restored.
    function trash(path: string, callback) {
        run(["gio", "trash", "--", path],
            finish((problem) => {
                if (!problem)
                    forgetRecents(path)
                callback(problem)
            }))
    }

    function showInFileManager(path: string) {
        Quickshell.execDetached(["xdg-open", path])
    }

    function createFolder(path: string, callback) {
        run_script("[ -e \"$1\" ] && { echo \"“${1##*/}” already exists here.\" >&2; exit 1; }; mkdir -- \"$1\"",
                   ["sh", path], finish(callback))
    }

    // The notebook is put together in a hidden folder and moved into place,
    // so the browser never sees it without its notebook.json (it would be
    // taken for a plain folder).
    function createNotebook(path: string, metadata, callback) {
        run_script("[ -e \"$2\" ] && { echo \"“${2##*/}” already exists here.\" >&2; exit 1; }\n"
                   + "tmp=$(mktemp -d \"${2%/*}/.new-notebook.XXXXXX\") || exit 1\n"
                   + "chmod 755 \"$tmp\" && printf '%s\\n' \"$1\" > \"$tmp/notebook.json\" && mv -- \"$tmp\" \"$2\" "
                   + "|| { rm -rf -- \"$tmp\"; exit 1; }",
                   ["sh", JSON.stringify(metadata, null, 4), path], finish(callback))
    }

    // Written in place (not replaced) so the browser's file watch keeps working.
    function writeMetadata(notebook: string, metadata, callback) {
        run_script("printf '%s\\n' \"$1\" > \"$2/notebook.json\"",
                   ["sh", JSON.stringify(metadata, null, 4), notebook], finish(callback))
    }

    // ---- Reading the tree ----

    // Every folder and notebook under `base` (hidden ones and anything inside
    // a notebook left out), as { folders: [...], notebooks: [...] } of paths.
    // `base` itself is the first folder.
    function listDirectories(base: string, callback) {
        run_script("cd \"$1\" && find . -mindepth 1 -name '.*' -prune -o -type d -print -o -name notebook.json -print",
                   ["sh", base],
                   (exitCode, stdout, stderr) => {
                       const lines = stdout.split("\n").filter(line => line.length > 0).map(line => line.substring(2))
                       const notebooks = lines.filter(line => line.endsWith("/notebook.json"))
                           .map(line => line.substring(0, line.lastIndexOf("/")))
                       const insideNotebook = dir => notebooks.some(notebook => dir.startsWith(notebook + "/"))
                       const folders = lines.filter(line => !line.endsWith("/notebook.json") && line !== "notebook.json"
                                                    && !notebooks.includes(line) && !insideNotebook(line))
                       callback({
                           folders: [base, ...folders.sort(naturalCompare).map(dir => base + "/" + dir)],
                           notebooks: notebooks.filter(dir => !insideNotebook(dir)).sort(naturalCompare).map(dir => base + "/" + dir)
                       })
                   })
    }

    // Everything under `base`, for search: { folders, notebooks, volumes }.
    // Each entry has `keys`, the lowercased text it can be found by: its own
    // names plus those of the folders (and notebook) it's in.
    function buildIndex(base: string, callback) {
        run_script("cd \"$1\" || exit 1\n"
                   + "find . -mindepth 1 -name '.*' -prune -o -type d -printf 'D\\t%P\\n' "
                   + "-o -type f \\( -iname '*.xopp' -o -iname '*.pdf' \\) -printf 'V\\t%T@\\t%P\\n'\n"
                   + "find . -mindepth 1 -name '.*' -prune -o -type f -name notebook.json -print "
                   + "| while IFS= read -r f; do printf 'N\\t%s\\t' \"${f#./}\"; tr -d '\\n\\t' < \"$f\"; echo; done",
                   ["sh", base],
                   (exitCode, stdout, stderr) => {
                       const dirs = []
                       const files = []   // [path, modified]
                       const metadata = new Map()
                       for (const line of stdout.split("\n")) {
                           const fields = line.split("\t")
                           if (fields[0] === "D") {
                               dirs.push(fields[1])
                           } else if (fields[0] === "V") {
                               files.push([fields[2], new Date(parseFloat(fields[1]) * 1000)])
                           } else if (fields[0] === "N" && fields[1].includes("/")) {
                               let meta = {}
                               try {
                                   meta = JSON.parse(fields.slice(2).join("") || "{}") ?? {}
                               } catch (e) {}
                               metadata.set(fields[1].substring(0, fields[1].lastIndexOf("/")), meta)
                           }
                       }

                       const lastPart = path => path.substring(path.lastIndexOf("/") + 1)
                       const parentOf = path => path.includes("/") ? path.substring(0, path.lastIndexOf("/")) : ""
                       const insideNotebook = dir => [...metadata.keys()].some(notebook => dir.startsWith(notebook + "/"))
                       // "Aerodynamics-1 › Theory" for where something is.
                       const placeOf = dir => dir.split("/").filter(part => part.length > 0).join(" › ")

                       const notebooks = []
                       for (const [dir, meta] of metadata) {
                           if (insideNotebook(dir))
                               continue
                           const name = (typeof meta.name === "string" && meta.name) || lastPart(dir)
                           notebooks.push({
                               kind: "notebook",
                               path: base + "/" + dir,
                               name: name,
                               color: (typeof meta.color === "string" && meta.color) || "#001115",
                               place: placeOf(parentOf(dir)),
                               keys: (name + " " + dir.split("/").join(" ")).toLowerCase()
                           })
                       }
                       const notebookAt = new Map(notebooks.map(notebook => [notebook.path, notebook]))

                       const folders = dirs.filter(dir => !metadata.has(dir) && !insideNotebook(dir)).map(dir => ({
                           kind: "folder",
                           path: base + "/" + dir,
                           name: lastPart(dir),
                           place: placeOf(parentOf(dir)),
                           keys: dir.split("/").join(" ").toLowerCase()
                       }))

                       const volumes = []
                       for (const [file, modified] of files) {
                           // Only files directly in a notebook are volumes.
                           const notebook = notebookAt.get(base + "/" + parentOf(file))
                           if (!notebook)
                               continue
                           const fileName = lastPart(file)
                           const parts = parseVolumeName(fileName)
                           volumes.push({
                               kind: "volume",
                               path: base + "/" + file,
                               modified: modified,
                               fileName: fileName,
                               title: parts.title,
                               number: parts.number,
                               notebookName: notebook.name,
                               notebookColor: notebook.color,
                               // Where the notebook is.
                               place: notebook.place,
                               keys: (parts.title + " " + fileName + " " + notebook.name + " "
                                      + parentOf(file).split("/").join(" ")).toLowerCase()
                           })
                       }

                       // Same names (every course's "Theory") ordered by place.
                       const byName = (a, b) => naturalCompare(a.name, b.name) || naturalCompare(a.place, b.place)
                       callback({
                           folders: folders.sort(byName),
                           notebooks: notebooks.sort(byName),
                           volumes: volumes.sort((a, b) => naturalCompare(a.title, b.title)
                                                           || naturalCompare(a.notebookName + a.place, b.notebookName + b.place))
                       })
                   })
    }

    // { notebooks, folders }: how many of each `dir` holds directly.
    function folderSummary(dir: string, callback) {
        run_script("cd \"$1\" || exit 1\n"
                   + "for d in */; do [ -d \"$d\" ] || continue; "
                   + "if [ -f \"$d/notebook.json\" ]; then echo N; else echo F; fi; done",
                   ["sh", dir],
                   (exitCode, stdout, stderr) => {
                       const lines = stdout.split("\n")
                       callback({
                           notebooks: lines.filter(line => line === "N").length,
                           folders: lines.filter(line => line === "F").length
                       })
                   })
    }

    // The names of the volumes (.xopp and .pdf files) directly in `dir`.
    function listVolumes(dir: string, callback) {
        run_script("cd \"$1\" || exit 1\n"
                   + "for f in *; do case \"$f\" in *.[xX][oO][pP][pP]|*.[pP][dD][fF]) "
                   + "[ -f \"$f\" ] && printf '%s\\n' \"$f\";; esac; done",
                   ["sh", dir],
                   (exitCode, stdout, stderr) => callback(stdout.split("\n").filter(line => line.length > 0)))
    }

    // { size, modified } of a file, or null if it can't be read.
    function fileInfo(path: string, callback) {
        run(["stat", "-c", "%s %Y", "--", path],
            (exitCode, stdout, stderr) => {
                const fields = stdout.trim().split(" ")
                if (exitCode !== 0 || fields.length < 2) {
                    callback(null)
                    return
                }
                callback({ size: parseInt(fields[0], 10), modified: new Date(parseInt(fields[1], 10) * 1000) })
            })
    }

    // The title stored inside a PDF, or "" if there isn't one.
    function pdfTitle(path: string, callback) {
        run_script("pdfinfo \"$1\" 2>/dev/null | sed -n 's/^Title: *//p'",
                   ["sh", path],
                   (exitCode, stdout, stderr) => callback(stdout.trim()))
    }

    function getPageCount(path, callback) {
        if (path.toLowerCase().endsWith(".xopp")) {
            run_script(
                        "gzip -dc \"$1\" | xmllint --xpath 'count(/xournal/page)' -",
                        ["sh", path],
                        (exitCode, stdout, stderr) => {
                            if (exitCode !== 0) {
                                callback(-1)
                                return
                            }

                            let count = parseInt(stdout.trim())

                            callback(isNaN(count) ? -1 : count)
                        })
        } else if (path.toLowerCase().endsWith(".pdf")) {
            run_script(
                        "pdfinfo \"$1\" | grep '^Pages:' | awk '{print $2}'",
                        ["sh", path],
                        (exitCode, stdout, stderr) => {
                            if (exitCode !== 0) {
                                callback(-1)
                                return
                            }

                            let count = parseInt(stdout.trim())

                            callback(isNaN(count) ? -1 : count)
                        })
        }
    }

    // Callbacks waiting for a thumbnail that's being made, by thumbnail path,
    // so two requests for the same one don't both write it.
    property var pendingThumbnails: ({})

    // Calls back with (thumbnailPath, "") once the thumbnail exists, or with
    // ("", reason) if it couldn't be made.
    function generateThumbnail(path, mTime, callback) {
        const kind = path.toLowerCase().endsWith(".xopp") ? "xopp"
                   : path.toLowerCase().endsWith(".pdf") ? "pdf"
                   : ""
        if (!kind)
            return

        const hash = Qt.md5(path)
        const thumbnailPath = root.thumbnailDir + hash + "_" + Qt.formatDateTime(mTime, "yyyyMMdd_HHmmss") + ".png"

        if (pendingThumbnails[thumbnailPath]) {
            pendingThumbnails[thumbnailPath].push(callback)
            return
        }
        pendingThumbnails[thumbnailPath] = [callback]

        // Reuse the thumbnail if it exists. Otherwise make it in a temporary
        // file and only move it into place once it's complete, so an
        // interrupted run never leaves a broken PNG that looks cached; then
        // delete the thumbnails of older versions of the file.
        run_script("[ -f \"$3\" ] && exit 0\n"
                   + "mkdir -p \"$4\" || exit 1\n"
                   + "tmp=\"$4.tmp-$$-$5\"\n"
                   + "if [ \"$1\" = xopp ]; then xournalpp-thumbnailer \"$2\" \"$tmp.png\"\n"
                   + "else pdftoppm -f 1 -singlefile -png -r 100 \"$2\" \"$tmp\"; fi\n"
                   + "[ $? -eq 0 ] && [ -s \"$tmp.png\" ] || { rm -f \"$tmp.png\"; exit 1; }\n"
                   + "rm -f \"$4$5\"_*.png\n"
                   + "mv -f \"$tmp.png\" \"$3\"",
                   ["sh", kind, path, thumbnailPath, root.thumbnailDir, hash],
                   (exitCode, stdout, stderr) => {
                       const callbacks = pendingThumbnails[thumbnailPath]
                       delete pendingThumbnails[thumbnailPath]
                       // Only the last line: the thumbnailers chat on stderr.
                       const problem = exitCode === 0 ? ""
                                     : (stderr.trim().split("\n").pop() || "The thumbnailer failed.")
                       if (problem)
                           console.warn(`Could not make a thumbnail for ${path}: ${stderr.trim()}`)
                       for (const waiting of callbacks)
                           waiting(problem ? "" : thumbnailPath, problem)
                   })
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
