pragma Singleton
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import QtQuick
import QtCore

// Browsing, searching and managing the notebook folders, recents and
// thumbnails. Opening files goes through open(), which uses Xournal++ on the
// tablet (see Xournalpp.qml) and the default PDF viewer on the desktop.
Singleton {
    id: root

    readonly property string thumbnailDir: Quickshell.env("HOME") +
                                           "/.cache/quickshell/corium/notebook-thumbnails/"

    readonly property string templateDir: (StandardPaths.writableLocation(StandardPaths.AppDataLocation) + "/corium/notebook-templates/").substring(7)

    // ---- Opening ----

    // path → anything, for every file open in Xournal++ (always empty on the
    // desktop). Only the taken branch is evaluated, so the desktop never
    // loads the Xournalpp service.
    readonly property var openFiles: Host.tablet ? Xournalpp.openFiles : ({})
    // path → time, for files launched whose window hasn't appeared yet.
    readonly property var opening: Host.tablet ? Xournalpp.opening : ({})

    // The opened file's window is showing (or, on the desktop, the viewer
    // has been launched).
    signal volumeShown(string path)
    // Xournal++ was launched but no window appeared.
    signal openTimedOut(string path)

    Connections {
        target: Host.tablet ? Xournalpp : null

        function onVolumeShown(path) { root.volumeShown(path) }
        function onOpenTimedOut(path) { root.openTimedOut(path) }
    }

    // A Markdown note was opened: the browser shows its preview.
    signal noteRequested(string path)

    // Opens a volume (in Xournal++ on the tablet, in the default viewer on
    // the desktop) or, for a Markdown note, asks the browser to preview it,
    // and records it as recent.
    function open(file) {
        recordRecent(file)
        if (isNote(file)) {
            noteRequested(file)
        } else if (Host.tablet) {
            Xournalpp.open(file)
        } else {
            Quickshell.execDetached(["xdg-open", file])
            volumeShown(file)
        }
    }

    function isOpen(path: string): bool {
        return openFiles[path] !== undefined
    }

    // Whether a volume inside `dir` (at any depth) is open.
    function hasOpenInside(dir: string): bool {
        return Object.keys(openFiles).some(path => path.startsWith(dir + "/"))
    }

    // Whether `fileName` is a document the browser shows (Host.documentExtensions).
    function isDocument(fileName: string): bool {
        const dot = fileName.lastIndexOf(".")
        return dot > 0 && Host.documentExtensions.includes(fileName.substring(dot + 1).toLowerCase())
    }

    function isNote(fileName: string): bool {
        return fileName.toLowerCase().endsWith(".md")
    }

    // What the browser calls a list of documents: "7 volumes" on the tablet
    // (Xournal++ files and PDFs alike), "3 PDFs · 12 notes" on the desktop.
    // "" for none.
    function describeDocuments(fileNames): string {
        const plural = (n, one, many) => n + " " + (n === 1 ? one : many)
        if (Host.documentExtensions.includes("xopp"))
            return fileNames.length > 0 ? plural(fileNames.length, "volume", "volumes") : ""
        const notes = fileNames.filter(name => isNote(name)).length
        const others = fileNames.length - notes
        const parts = []
        if (others > 0)
            parts.push(plural(others, "PDF", "PDFs"))
        if (notes > 0)
            parts.push(plural(notes, "note", "notes"))
        return parts.join(" · ")
    }

    // ---- Markdown notes (desktop) ----

    // Opens a note in nvim, in a floating terminal on the current workspace.
    function editNote(path: string) {
        const dir = path.substring(0, path.lastIndexOf("/"))
        const quote = text => "'" + text.replace(/'/g, "'\\''") + "'"
        const command = Host.noteTerminal + " --class corium-note --directory " + quote(dir) + " nvim -- " + quote(path)
        // JSON string syntax is valid Lua for anything a path contains.
        Hyprland.dispatch("hl.dsp.exec_cmd(" + JSON.stringify(command) + ", { float = true, size = { 1100, 750 } })")
        volumeShown(path)
    }

    // { heading, excerpt } of a note's text: its first "# " heading (or ""),
    // and the start of its first paragraph, without Markdown syntax.
    function noteSummary(text: string): var {
        const body = text.replace(/^---\n[\s\S]*?\n---\n/, "").replace(/%%[\s\S]*?%%/g, "")
        const heading = (body.match(/^#\s+(.+)$/m) ?? ["", ""])[1].replace(/==/g, "").replace(/\s+/g, " ").trim()
        const excerpt = body.split("\n")
            .filter(line => line.trim().length > 0 && !/^(#|```|---|> \[!|\|)/.test(line.trim()))
            .slice(0, 3)
            .join(" ")
            .replace(/!?\[\[([^\]|]+)\|([^\]]+)\]\]/g, "$2")
            .replace(/!?\[\[([^\]]+)\]\]/g, "$1")
            .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
            .replace(/[*_`>~=]+|^\s*[-+] (\[.\] )?/g, "")
            .replace(/\s+/g, " ")
            .trim()
        return { heading: heading, excerpt: excerpt.substring(0, 200) }
    }

    readonly property var imageExtensions: ["png", "jpg", "jpeg", "gif", "webp", "svg", "bmp"]

    function isImage(name: string): bool {
        return imageExtensions.includes(name.substring(name.lastIndexOf(".") + 1).toLowerCase())
    }

    // Obsidian syntax on one line of text (outside code blocks), as plain
    // Markdown that Qt can show: [[target|alias]] links become note:target
    // links, embeds of non-images a label, ==highlight== bold, and callouts
    // a bold first line.
    function convertLine(line: string): string {
        return line
            .replace(/==([^=\n]+)==/g, "**$1**")
            .replace(/!\[\[([^\]|]+)(\|[^\]]*)?\]\]/g, (m, target) => "*[embedded: " + target + "]*")
            .replace(/\[\[([^\]|#]*)(#[^\]|]*)?\|([^\]]+)\]\]/g,
                     (m, target, section, alias) => "[" + alias + "](note:" + encodeURIComponent(target || "") + ")")
            .replace(/\[\[([^\]|#]*)(#[^\]|]*)?\]\]/g,
                     (m, target, section) => "[" + (target || "") + (section ? " › " + section.substring(1) : "")
                                              + "](note:" + encodeURIComponent(target || "") + ")")
            .replace(/^(>\s*)\[!(\w+)\][+-]?\s*(.*)$/,
                     (m, quote, kind, title) => quote + "**" + (title || kind.charAt(0).toUpperCase() + kind.substring(1)) + "**  ")
    }

    // A note's text, split for showing: [{ kind: "markdown", text }],
    // [{ kind: "image", name }] for each image embed (![[x.png]], or
    // ![alt](path) with a local path), and [{ kind: "mermaid", source }] for
    // each ```mermaid block; images and diagrams go on their own. Front
    // matter and %%comments%% are dropped; other code blocks are left as
    // they are.
    function noteToBlocks(text: string): var {
        const body = text.replace(/^---\n[\s\S]*?\n---\n/, "").replace(/%%[\s\S]*?%%/g, "")
        const blocks = []
        let current = []
        const flush = () => {
            if (current.join("").trim().length > 0)
                blocks.push({ kind: "markdown", text: current.join("\n") })
            current = []
        }
        const imagePattern = /!\[\[([^\]|]+)(?:\|[^\]]*)?\]\]|!\[[^\]]*\]\(([^)\s]+)[^)]*\)/g
        let inCode = false
        // Lines of the ```mermaid block being read, or null.
        let mermaid = null
        for (const line of body.split("\n")) {
            if (mermaid !== null) {
                if (/^\s*(```|~~~)\s*$/.test(line)) {
                    blocks.push({ kind: "mermaid", source: mermaid.join("\n") })
                    mermaid = null
                } else {
                    mermaid.push(line)
                }
                continue
            }
            if (!inCode && /^\s*(```|~~~)\s*mermaid\s*$/i.test(line)) {
                flush()
                mermaid = []
                continue
            }
            if (/^\s*(```|~~~)/.test(line)) {
                inCode = !inCode
                current.push(line)
                continue
            }
            if (inCode) {
                current.push(line)
                continue
            }
            let rest = line
            let match
            let last = 0
            let split = false
            imagePattern.lastIndex = 0
            while ((match = imagePattern.exec(line)) !== null) {
                const target = match[1] ?? decodeURIComponent(match[2])
                if (!isImage(target) || /^[a-z]+:/i.test(target))
                    continue
                const before = line.substring(last, match.index)
                if (before.trim().length > 0)
                    current.push(convertLine(before))
                flush()
                blocks.push({ kind: "image", name: target })
                last = match.index + match[0].length
                split = true
            }
            rest = split ? line.substring(last) : line
            if (!split || rest.trim().length > 0)
                current.push(convertLine(rest))
        }
        // An unclosed diagram block: show it as written.
        if (mermaid !== null)
            current.push("```mermaid", ...mermaid)
        flush()
        return blocks
    }

    readonly property string mermaidDir: Quickshell.env("HOME") + "/.cache/quickshell/corium/mermaid/"
    // Callbacks waiting for a diagram being rendered, by PNG path.
    property var pendingDiagrams: ({})
    // Diagrams waiting their turn: [{ pngPath, source }]. Each render starts
    // a headless Chrome, so they run one at a time (a note with ten diagrams
    // would otherwise start ten browsers at once).
    property var diagramQueue: []
    property bool diagramRunning: false

    // Renders a Mermaid diagram to a PNG (2× scale, dark theme, transparent)
    // with mermaid-cli (`mmdc`), using an installed Chrome/Chromium if there
    // is one. Cached by the source's hash. Calls back with (pngPath, "") or
    // ("", reason); the reason is "missing" if mmdc isn't installed.
    function renderMermaid(source: string, callback) {
        const pngPath = mermaidDir + Qt.md5(source) + ".png"
        if (pendingDiagrams[pngPath]) {
            pendingDiagrams[pngPath].push(callback)
            return
        }
        pendingDiagrams[pngPath] = [callback]
        diagramQueue.push({ pngPath: pngPath, source: source })
        renderNextDiagram()
    }

    function renderNextDiagram() {
        if (diagramRunning || diagramQueue.length === 0)
            return
        diagramRunning = true
        const { pngPath, source } = diagramQueue.shift()
        run(["sh", "-c",
             "[ -s \"$3\" ] && exit 0\n"
             + "PATH=\"$HOME/.local/bin:$HOME/.npm-global/bin:$PATH\"\n"
             + "command -v mmdc >/dev/null || exit 127\n"
             + "mkdir -p \"$2\" && tmp=$(mktemp -d \"$2.render.XXXXXX\") || exit 1\n"
             + "printf '%s\\n' \"$1\" > \"$tmp/in.mmd\"\n"
             + "set --\n"
             + "for c in google-chrome-stable chromium google-chrome chromium-browser; do\n"
             + "  p=$(command -v \"$c\") && { printf '{\"executablePath\":\"%s\"}' \"$p\" > \"$tmp/puppeteer.json\"; "
             + "set -- -p \"$tmp/puppeteer.json\"; break; }\n"
             + "done\n"
             + "timeout 60 mmdc -q -i \"$tmp/in.mmd\" -o \"$tmp/out.png\" -t dark -b transparent -s 2 \"$@\" >&2 "
             + "&& [ -s \"$tmp/out.png\" ] && mv -f \"$tmp/out.png\" \"$0\"\n"
             + "status=$?; rm -rf \"$tmp\"; exit $status",
             pngPath, source, mermaidDir, pngPath],
            (exitCode, stdout, stderr) => {
                const callbacks = pendingDiagrams[pngPath]
                delete pendingDiagrams[pngPath]
                const problem = exitCode === 0 ? ""
                              : exitCode === 127 ? "missing"
                              : (stderr.trim().split("\n").pop() || "mmdc failed.")
                if (problem && problem !== "missing")
                    console.warn("Could not render a Mermaid diagram: " + stderr.trim())
                for (const waiting of callbacks)
                    waiting(problem ? "" : pngPath, problem)
                diagramRunning = false
                renderNextDiagram()
            })
    }

    // Image files under `base` (hidden folders skipped), for embeds: calls
    // back with { "lowercased file name": path }.
    function listImages(base: string, callback) {
        const args = []
        for (const extension of imageExtensions)
            args.push(...(args.length > 0 ? ["-o"] : []), "-iname", "*." + extension)
        run(["find", base, "-mindepth", "1", "-name", ".*", "-prune", "-o", "-type", "f", "(", ...args, ")", "-print"],
            (exitCode, stdout, stderr) => {
                const images = {}
                for (const path of stdout.split("\n")) {
                    const name = path.substring(path.lastIndexOf("/") + 1).toLowerCase()
                    if (name && !images[name])
                        images[name] = path
                }
                callback(images)
            })
    }

    // The note an Obsidian link names ("Folder/Note" or just "Note"): an
    // .md file under `base` with that name, preferring one next to `from`.
    // Calls back with its path, or "".
    function findNote(base: string, name: string, from: string, callback) {
        const fileName = name.substring(name.lastIndexOf("/") + 1)
        run(["find", base, "-mindepth", "1", "-name", ".*", "-prune", "-o", "-type", "f",
             "-iname", (/\.md$/i.test(fileName) ? fileName : fileName + ".md"), "-print"],
            (exitCode, stdout, stderr) => {
                const lowered = name.toLowerCase().replace(/\.md$/, "")
                const found = stdout.split("\n").filter(line => line.length > 0
                                                         && line.toLowerCase().replace(/\.md$/, "").endsWith(lowered))
                const fromDir = from.substring(0, from.lastIndexOf("/") + 1)
                callback(found.find(path => path.startsWith(fromDir)) ?? found[0] ?? "")
            })
    }

    // Notes under `base` whose text contains every one of `terms` (case
    // ignored), at most 50: [{ path, line }] with the first line that has the
    // first term.
    function searchNotes(base: string, terms, callback) {
        if (terms.length === 0) {
            callback([])
            return
        }
        run(["bash", "-c",
             // From the absolute path: --exclude-dir='.*' would also skip ".".
             "base=$1; shift; first=$1\n"
             + "grep -rlZiF --include='*.md' --include='*.MD' --exclude-dir='.*' -e \"$first\" -- \"$base\" 2>/dev/null "
             + "| while IFS= read -r -d '' f; do\n"
             + "  for t; do grep -qiF -e \"$t\" \"$f\" || continue 2; done\n"
             + "  printf '%s\\t%s\\n' \"$f\" \"$(grep -m1 -iF -e \"$first\" \"$f\" | cut -c1-300)\"\n"
             + "done | head -n 50",
             "bash", base, ...terms],
            (exitCode, stdout, stderr) => {
                const results = []
                for (const line of stdout.split("\n")) {
                    const tab = line.indexOf("\t")
                    if (tab > 0)
                        results.push({ path: line.substring(0, tab), line: line.substring(tab + 1).trim() })
                }
                callback(results)
            })
    }

    // FolderListModel name filters for the documents, in both cases.
    readonly property var documentNameFilters: {
        const filters = []
        for (const extension of Host.documentExtensions)
            filters.push("*." + extension, "*." + extension.toUpperCase())
        return filters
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
                   + "-o -type f -printf 'V\\t%T@\\t%P\\n'\n"
                   + "find . -mindepth 1 -name '.*' -prune -o -type f -name notebook.json -print "
                   + "| while IFS= read -r f; do printf 'N\\t%s\\t' \"${f#./}\"; tr -d '\\n\\t' < \"$f\"; echo; done",
                   ["sh", base],
                   (exitCode, stdout, stderr) => {
                       const dirs = []
                       const files = []   // [path, modified]
                       // Directories with a document in them at any depth.
                       const withContent = new Set()
                       const metadata = new Map()
                       for (const line of stdout.split("\n")) {
                           const fields = line.split("\t")
                           if (fields[0] === "D") {
                               dirs.push(fields[1])
                           } else if (fields[0] === "V" && isDocument(fields[2])) {
                               files.push([fields[2], new Date(parseFloat(fields[1]) * 1000)])
                               for (let dir = fields[2]; dir.includes("/");) {
                                   dir = dir.substring(0, dir.lastIndexOf("/"))
                                   withContent.add(dir)
                               }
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

                       // Only directories with documents, where that's asked for.
                       const shown = dir => !Host.documentsAnywhere || withContent.has(dir)

                       const notebooks = []
                       for (const [dir, meta] of metadata) {
                           if (insideNotebook(dir) || !shown(dir))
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

                       const folders = dirs.filter(dir => !metadata.has(dir) && !insideNotebook(dir) && shown(dir)).map(dir => ({
                           kind: "folder",
                           path: base + "/" + dir,
                           name: lastPart(dir),
                           place: placeOf(parentOf(dir)),
                           keys: dir.split("/").join(" ").toLowerCase()
                       }))

                       const volumes = []
                       for (const [file, modified] of files) {
                           // Only files directly in a notebook are volumes,
                           // unless documents are shown anywhere: then a
                           // file in a plain folder is labelled with it.
                           let notebook = notebookAt.get(base + "/" + parentOf(file))
                           if (!notebook && (!Host.documentsAnywhere || insideNotebook(parentOf(file))))
                               continue
                           if (!notebook) {
                               const dir = parentOf(file)
                               notebook = {
                                   name: dir ? lastPart(dir) : lastPart(base),
                                   color: "",
                                   place: placeOf(parentOf(dir))
                               }
                           }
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

    // { notebooks, folders, documents }: how many notebooks and folders `dir`
    // holds directly, and the names of its documents (only with
    // Host.documentsAnywhere).
    // `contentDirs`, from listContentDirs, leaves out empty ones.
    function folderSummary(dir: string, contentDirs, callback) {
        run_script("cd \"$1\" || exit 1\n"
                   + "for d in */; do [ -d \"$d\" ] || continue; "
                   + "if [ -f \"$d/notebook.json\" ]; then echo \"N$d\"; else echo \"F$d\"; fi; done\n"
                   + "for f in *; do [ -f \"$f\" ] && echo \"D$f\"; done",
                   ["sh", dir],
                   (exitCode, stdout, stderr) => {
                       const lines = stdout.split("\n").filter(line => line.length > 1)
                       const shown = line => !contentDirs
                                             || contentDirs.has(dir + "/" + line.substring(1, line.length - 1))
                       callback({
                           notebooks: lines.filter(line => line[0] === "N" && shown(line)).length,
                           folders: lines.filter(line => line[0] === "F" && shown(line)).length,
                           documents: Host.documentsAnywhere
                                      ? lines.filter(line => line[0] === "D" && isDocument(line.substring(1)))
                                             .map(line => line.substring(1))
                                      : []
                       })
                   })
    }

    // The names of the volumes (documents, see isDocument) directly in `dir`.
    function listVolumes(dir: string, callback) {
        run_script("cd \"$1\" || exit 1\nfor f in *; do [ -f \"$f\" ] && printf '%s\\n' \"$f\"; done",
                   ["sh", dir],
                   (exitCode, stdout, stderr) => callback(stdout.split("\n")
                                                          .filter(line => line.length > 0 && isDocument(line))))
    }

    // With Host.documentsAnywhere: every directory under `base` (and `base`)
    // that has a document in it at any depth, as a Set of paths. Hidden
    // folders are skipped. Calls back with null otherwise (show everything).
    function listContentDirs(base: string, callback) {
        if (!Host.documentsAnywhere) {
            callback(null)
            return
        }
        run_script("cd \"$1\" && find . -mindepth 1 -name '.*' -prune -o -type f -print",
                   ["sh", base],
                   (exitCode, stdout, stderr) => {
                       const dirs = new Set([base])
                       for (const line of stdout.split("\n")) {
                           if (!line || !isDocument(line))
                               continue
                           let dir = line.substring(2, line.lastIndexOf("/"))
                           while (dir.length > 0 && !dirs.has(base + "/" + dir)) {
                               dirs.add(base + "/" + dir)
                               const slash = dir.lastIndexOf("/")
                               dir = slash > 0 ? dir.substring(0, slash) : ""
                           }
                       }
                       callback(dirs)
                   })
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
