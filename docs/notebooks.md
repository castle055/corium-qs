# Notebooks

The bar is built around taking handwritten notes in Xournal++. Two widgets
deal with that:

- the **notebook launcher** (leftmost button): recent volumes, search,
  browsing notebooks with page thumbnails, opening volumes, and creating,
  editing, moving and trashing notebooks, folders and volumes;
- **open notebooks** (middle of the bar): one tab per open Xournal++ window.

## On-disk layout

```
~/Notes/Notebooks/                     basePath (hardcoded in widgets/NotebookLauncher.qml)
├── Some Folder/                       a plain directory → shown as a folder row
│   └── Aerodynamics-1/                a *notebook*: has notebook.json
│       ├── notebook.json
│       ├── 00_Intro.xopp              "volumes": every .xopp / .pdf in the folder
│       ├── 01_Untitled.xopp
│       └── .templates/                optional per-notebook templates
│           └── Theory.xopp
└── Agenda/
    └── notebook.json
```

A directory is a **notebook** if it contains `notebook.json`; otherwise it's a
folder you can navigate into. The file can be empty-ish; all fields are
optional (the comments below are for explanation only; JSON doesn't allow
them):

```json
{
    "name": "Scratch Notes",          // shown instead of the folder name
    "color": "#002200",               // card background, default #001115
    "template": "College/Theory"      // template for new volumes, see below
}
```

`notebook.json` is watched, so edits show up live.

**Volume names.** A volume called `03_Boundary_Layers.xopp` shows as number
`03` and title "Boundary Layers": a number is two or three digits followed by
`_` (or nothing), the extension is dropped and `_` becomes a space. Longer
runs of digits are part of the title, so `2019_exam.pdf` is unnumbered
("2019 exam"). Volumes, notebooks and folders are all in natural order: case
is ignored and runs of digits compare as numbers, so `99_…` comes before
`100_…` and "Lecture 2" before "Lecture 10".

## Browsing (`widgets/notebooks/`)

```
NotebookManager          header (back, home, title, search), footer, editor page, messages
├─ RecentStrip           at the root only: Xournalpp.recentVolumes, labelled with their notebook
├─ NotebookDirView       lists one directory (in a vertical Flickable)
│  ├─ NotebookDirectoryModel   splits subdirectories into "folders" and "notebooks"
│  │  └─ NotebookMarker (one per subdirectory)   loads <dir>/notebook.json
│  ├─ DirectoryPreview   folder row with "2 notebooks" etc.; tap → changeDir, ⋮ → edit
│  └─ NotebookPreview    one card per notebook: name, summary, +, ⋮, strip of volumes
│     └─ NotebookVolumeCard   thumbnail, number/page/⋮ badges, title; tap → Xournalpp.open
│        └─ XoppThumbnail     asks Xournalpp.generateThumbnail, shows the PNG
├─ SearchResults         replaces the browser while searching
├─ footer                "New notebook" / "New folder" (in currentPath)
└─ Loader                the editor page, over everything while editorOpen
   ├─ NotebookEditor     new or existing notebook
   ├─ VolumeEditor       existing volume
   ├─ NewVolumeEditor    "+" on a notebook card
   └─ FolderEditor       new or existing folder
      (all are a Sheet; existing things also get a ManageSection)
```

- **NotebookManager** keeps `currentPath`; "back" strips the last path
  component, "home" goes to `basePath`. Both are disabled at the root. When
  the popup closes, `NotebookLauncher` calls `reset()`, which closes the
  editor page and leaves search.
- **NotebookDirectoryModel** uses a `FolderListModel` for subdirectories and
  an `Instantiator` that creates a `NotebookMarker` per directory. Each marker
  tries to load `notebook.json` synchronously; "ready" means it either loaded
  or failed. Two `ScriptModel`s (`directories`, `notebooks`) are recomputed
  whenever a `generation` counter is bumped (on add/remove/ready, and when a
  notebook's display name changes). That counter is the trick that makes
  `ScriptModel.values` re-evaluate; the comments in the file explain it. Both
  lists are sorted by what's shown (the display name for notebooks).
- **DirectoryPreview** is a full-width row, so names that only differ at the
  end ("Aerodynamics-1", "Aerodynamics-2") aren't cut off. Its summary
  ("1 folder · 3 notebooks", "Empty") comes from `Xournalpp.folderSummary`.
- **NotebookPreview**:
  - Header: the display name, a summary ("7 volumes · updated 2 h ago", from
    the newest file's mtime), **+** (opens `NewVolumeEditor`) and **⋮**
    (`NotebookEditor`). An empty notebook says "No volumes yet" instead of
    showing a strip.
  - The strip is a horizontal `ListView` (cards are only created near the
    visible area) over a `ScriptModel` of the folder's `*.xopp` / `*.pdf`
    files in natural order. `FolderListModel` can't sort that way, so the
    files are copied into an array and sorted; a `generation` counter bumped
    on the model's `dataChanged` makes saves (same files, new mtimes) show up.
  - When the listing first loads, the strip is centred on the volume opened
    most recently (`Xournalpp.recents`), or else the one modified most
    recently. After that it stays where you scroll it.
  - An `EdgeFade` covers each edge with more volumes beyond it.
  - Thumbnails are 92×129. Search can outline a card for a moment
    (`highlighted`).
- **NotebookVolumeCard**:
  - Shows the title (two lines at most) under the thumbnail, and the number
    in a badge at the top-left. The page-count badge says "…" while counting
    and an amber "?" if the file couldn't be read, and uses a PDF icon for
    PDFs. "Untitled" volumes are dimmed and italic.
  - The page count is read again whenever the file's mtime changes.
  - Delegates can be reused for another file (ScriptModel matches rows by
    position), so the card and its thumbnail react to `file_path` changing,
    not just `file_modified`. Callbacks that arrive after the card is gone or
    reused are dropped.
  - States: darker while pressed; "Opening…" with a spinner while
    `Xournalpp.opening` has it; an accent ring and a dot before the title while
    it's open in Xournal++ (`Xournalpp.openFiles`).
  - Hovering a cut-off title for half a second shows the full file name (mouse
    and hovering pens only).
  - With `showNotebook` (the Recent strip), the title takes one line and the
    notebook's colour and name the second.
- **XoppThumbnail** shows a blank page with the file type's icon until the PNG
  is ready, and the same page with a warning sign (and `error` set) if it
  couldn't be made or read. It regenerates when the path or mtime changes,
  and resets `image.source` to `""` first to defeat Qt's image cache.

## Opening volumes

Everything opens volumes through `Xournalpp.open(path)`:

- **Already open** (it's in `Xournalpp.openFiles`): switches to its window's
  workspace instead of starting a second Xournal++ on the same file, where
  whichever window saved last would win.
- **Otherwise** it launches `xournalpp <path>` and puts the path in
  `Xournalpp.opening`, so the card shows "Opening…". More taps on it are
  ignored meanwhile.
- **When the window appears** (the path shows up in `openFiles`), or straight
  away when switching to an open one, the service emits `volumeShown` and
  `NotebookLauncher` closes the popup. Closing earlier would leave you looking
  at nothing for a second; leaving it open would put its backdrop over the
  page, swallowing your first tap.
- **If no window appears within 15 s**, the "Opening…" state ends and the
  manager shows a message above the footer (`openTimedOut`).

`openFiles` depends on the Hyprland hook described under
[Open-notebook tabs](#open-notebook-tabs): each `doc:xournal-<pid>` workspace
is mapped to a file by reading `/proc/<pid>/cmdline` (relative paths resolved
against the process's cwd). If the window title names a different file (after
Save As), that name in the same folder is used instead. Without the hook,
nothing is detected as open and opens time out with the message.

## Recent

`Xournalpp.open` records every path it opens. The root folder shows the last
eight that still exist (`Xournalpp.recentVolumes`) in a strip above the
folders, each labelled with its notebook's colour and name. The list (up to
40 paths) is stored in `~/.local/state/quickshell/by-shell/<id>/notebooks.json`.
Missing files are dropped each time the popup opens, and moving or trashing
something through the editors updates the paths.

## Search

The search button in the header turns the title into a search field. Starting
a search builds an index of the whole tree with one `find`
(`Xournalpp.buildIndex`). Every word typed has to appear in something's name
or in the names of the notebook and folders it's in, so "aero theory" finds
the Theory notebooks under the Aerodynamics folders and their volumes.

- **Results**: notebooks and folders (tap to go there; a notebook is scrolled
  to and outlined) and volumes (tap to open), each with where it is and its
  notebook's colour. Volumes whose own title matches come first; at most 50
  are shown.
- **Keys**: Enter opens the first result, Escape or the back arrow leaves
  search.
- PDF titles aren't searched, only file names.

## Editing

Every folder row and notebook card has a ⋮ button, and so does every volume
(the badge at the top-right of the thumbnail; right-click or press-and-hold
on the thumbnail works too). It opens an editor page over the browser; the
footer and the notebook cards' **+** open editors in "create" mode. The views
pass a target object up through `edit(target)` signals to
`NotebookManager.openEditor`; the kinds are listed at the top of
`NotebookManager.qml`.

Each editor is a form with Save/Cancel, then (for existing things) a
**Manage** row whose actions happen straight away:

| | Form | Other actions |
| --- | --- | --- |
| Notebook | name (`notebook.json` `name`; empty = folder name), folder name, colour (12 swatches or a hex code), template (`TemplatePicker`) | |
| Volume | number and title; a live "Saved as …" shows the file name; for PDFs, "Use this title" with the title stored in the PDF | Open / Switch to it, Duplicate |
| Folder | name | |
| All of them | | Show in files, Move to…, Trash |

- **Saving a notebook** merges into the existing `notebook.json`, so fields
  the editor doesn't know about are kept. Picking the "Default" template
  removes `template`. The folder is renamed after the metadata is written.
- **New notebooks** take the name as the folder name and get
  `notebook.json` with `color` (and `template` if not the default). They're
  built in a hidden temporary folder and moved into place, because a folder
  that shows up without its `notebook.json` is classified as a plain folder
  and stays that way.
- **Volume names** are written back with spaces as underscores
  (`03` + "Boundary Layers" → `03_Boundary_Layers.xopp`), the reverse of the
  caption. Nothing is renamed if neither field was touched. **Duplicate**
  copies to the next free number with " copy" added to the title. The volume
  editor only needs the path; it reads the size, dates, page count and the
  next number itself, so the Recent strip and search can open it too.
- **Open volumes are protected.** While a volume is open in Xournal++, its
  editor can't rename, move or trash it, and a notebook or folder containing
  one can't have its folder renamed, moved or trashed: Xournal++ would keep
  saving (and autosaving, to a hidden `.<name>.autosave.xopp`) at the old
  path. The editors say why; "Switch to it" takes you to the window.
- **Move to…** lists folders (for folders and notebooks) or other notebooks
  (for volumes) under `basePath`, from `Xournalpp.listDirectories`; where it
  already is, itself and its subfolders are left out.
- **Trash** asks for a second tap, then uses `gio trash`, so it can be
  restored from `~/.local/share/Trash`. (It fails on tmpfs, which has no
  trash; the error is shown.)
- Nothing ever overwrites: renames, moves, copies and creations fail with
  "“name” already exists" instead. Errors appear in a red banner under the
  editor's title.

The launcher popup has `keyboardFocus: true` for the text fields.

## Creating a new volume

**+** on a notebook card opens `NewVolumeEditor`:

1. The number is filled in: one more than the highest volume number in the
   notebook (unnumbered files don't count), two digits, three past 99. The
   title is focused, with "Untitled" as the placeholder, so pressing Enter
   straight away creates `NN_Untitled.xopp`.
2. The template chips start on the notebook's template.
3. **Create and open** calls `Xournalpp.createNewVolume(dir, name, template,
   callback)`. The template is looked up in this order:
   1. `<notebook>/.templates/<template>.xopp`
   2. `~/.local/share/quickshell/corium/notebook-templates/<template>.xopp`
   3. `~/.local/share/quickshell/corium/notebook-templates/default.xopp`
4. It's copied without overwriting anything, and the new file is opened once
   the copy has finished. If there's no template at all, or the name already
   exists, the sheet stays open and says so.

`template` is a name relative to a templates folder and may contain slashes
(`"College/Theory"`) to use subfolders. A trailing `.xopp` is accepted and
ignored, so `"Theory"` and `"Theory.xopp"` mean the same thing. When
`notebook.json` has no `template`, `"default"` is used.

## Thumbnails and page counts

Both are done in [`services/Xournalpp.qml`](../services/Xournalpp.qml); see
[services.md](services.md#xournalpp). Thumbnails are cached in
`~/.cache/quickshell/corium/notebook-thumbnails/` keyed by path hash and
mtime; it's safe to delete that folder.

Tools needed: `xournalpp-thumbnailer` (ships with Xournal++), `pdftoppm` and
`pdfinfo` (poppler), `gzip`, `xmllint` (libxml2).

## Open-notebook tabs

[`widgets/OpenNotebooks.qml`](../widgets/OpenNotebooks.qml) shows Hyprland
workspaces whose name starts with `doc:`. **This repo doesn't create those.**
The Hyprland config (`~/.config/hypr/hyprland.lua`) has a `window.open` hook
that moves every new Xournal++ window (`initial_class ==
"com.github.xournalpp.xournalpp"`) to its own workspace named
`doc:xournal-<pid>` and follows it:

```lua
hl.on("window.open", function(w)
    if w.initial_class ~= "com.github.xournalpp.xournalpp" then return end
    hl.dispatch(hl.dsp.window.move({
        window = w, workspace = "name:doc:xournal-" .. w.pid, follow = true,
    }))
end)
```

If the tabs stop appearing, check that hook first. Workspace naming only has
to keep the `doc:` prefix for the bar to pick it up, but the launcher's
open-volume detection also needs the `-<pid>` at the end.

Tab label is the window title minus ` - Xournal++` and the file extension.
Tabs work like browser tabs: each is at most 180 px wide and they shrink
evenly (down to 72 px) as more are opened; names that don't fit are elided
with `…`, and hovering an elided tab for half a second shows the full name in
a small popup below it. Closing a tab sends the
window a normal close request (so Xournal++ can still ask to save), after first
switching away if that workspace was focused, so you don't end up on an empty
workspace.
