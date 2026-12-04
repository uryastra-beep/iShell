//@ pragma AppId com.ishell.finder
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Effects
import QtQuick.Controls.impl as Impl
import "components"
import "apps/mac"
import "apps/finder"

// iShell Finder: the macOS file manager as a real file manager. Its own app:  qs -p ~/Claude/iShell/finder.qml
// Look: macOS 26/27 (measured against the references in ref/user and ref/finder, light and dark through MacStyle).
// All file work goes through scripts/finder-ops.py (copy / move / trash / restore / rename ... with conflicts, progress and errors).
ShellRoot {
    id: app

    // ---- state
    property string path: Quickshell.env("FINDER_PATH") || Quickshell.env("HOME")
    // ---- picker mode (xdg-desktop-portal FileChooser): FINDER_PICK_OUT=<result json file>; set by scripts/ishell-portal.py
    // Normal launches are RESIDENT: closing the window only hides it (the process stays, so the next open is instant instead of a 3-10 s cold
    // start), and the poll timers stop while it is hidden. `ishell-finder --warm` starts it hidden (FINDER_HIDDEN=1). A portal picker
    // instance (FINDER_PICK_OUT set) is not resident: it quits when done. A resident Finder can also be turned into a picker at runtime:
    //   qs -p finder.qml ipc call finder.pick start <out.json> <multi 0|1> <dirs 0|1> <title> <label>     (Airdrop uses it to attach files)
    readonly property bool resident: (Quickshell.env("FINDER_PICK_OUT") || "") === "" && !Quickshell.env("ISHELL_HARNESS")
    property bool winVisible: Quickshell.env("FINDER_HIDDEN") !== "1"
    property string pickOut: Quickshell.env("FINDER_PICK_OUT") || ""
    readonly property bool picking: pickOut !== ""
    property bool pickMulti: Quickshell.env("FINDER_PICK_MULTI") === "1"
    property bool pickDirs: Quickshell.env("FINDER_PICK_DIRS") === "1"
    property bool pickSave: Quickshell.env("FINDER_PICK_SAVE") === "1"
    property string pickLabelV: Quickshell.env("FINDER_PICK_LABEL") || ""
    readonly property string pickLabel: pickLabelV !== "" ? pickLabelV : (pickSave ? "Save" : pickDirs ? "Choose" : "Open")
    property string pickTitle: Quickshell.env("FINDER_PICK_TITLE") || ""
    property var pickGlobs: (Quickshell.env("FINDER_PICK_GLOBS") || "").split("|").filter(g => g !== "")
    property string viewBeforePick: "icons"
    property bool pathBarBeforePick: true
    function startPick(out, multi, dirs, title, label) {
        if (picking) endPick(false);
        viewBeforePick = view; pathBarBeforePick = showPathBar;
        pickOut = out; pickMulti = multi; pickDirs = dirs; pickSave = false; pickTitle = title; pickLabelV = label; pickGlobs = [];
        showPathBar = false; if (!dirs) view = "list";
        sel = ({}); winVisible = true;
    }
    function endPick(hide) {   // back to a normal Finder window
        pickOut = ""; pickMulti = false; pickDirs = false; pickSave = false; pickTitle = ""; pickLabelV = ""; pickGlobs = [];
        view = viewBeforePick; showPathBar = pathBarBeforePick; sel = ({});
        if (hide) winVisible = false;
    }
    function leave() {   // close / cancel / done
        if (!resident && !pickOutResident) { Qt.quit(); return; }
        if (picking && pickOutResident) { endPick(true); return; }
        winVisible = false;
    }
    property bool pickOutResident: false
    readonly property var pickRe: pickGlobs.length ? new RegExp("^(" + pickGlobs.map(g => g.replace(/[.+^${}()|[\]\\]/g, "\\$&").replace(/\*/g, ".*").replace(/\?/g, ".")).join("|") + ")$", "i") : null
    readonly property int pickBarH: picking ? 58 : 0
    property string pickName: Quickshell.env("FINDER_PICK_NAME") || ""
    function pickDone(paths) {
        pickOutResident = resident;
        pickWrite.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "x", JSON.stringify({ paths: paths }), pickOut];
        pickWrite.running = true;
    }
    Process { id: pickWrite; onExited: app.leave() }
    function pickConfirm() {
        if (pickSave) { if (pickName.trim() !== "") pickDone([path + "/" + pickName.trim()]); return; }
        const ps = selPaths.filter(p => { const it = itemFor(p); return it && (pickDirs ? it.kind === "dir" : it.kind !== "dir"); });
        if (ps.length) pickDone(pickMulti ? ps : [ps[0]]);
        else if (pickDirs && !isTrash && !isRecents && !isTagView) pickDone([path]);
    }
    function cancelPick() {   // a resident picker answers "no files" so the caller stops waiting; a portal picker just exits (no file = cancelled)
        if (resident && pickOutResident) { pickWrite.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "x", JSON.stringify({ paths: [] }), pickOut]; pickWrite.running = true; }
        else Qt.quit();
    }
    property var backStack: []
    property var fwdStack: []
    property string view: "icons"             // icons | list | columns | gallery
    property var items: []
    property string lastJson: ""
    property var sel: ({})                    // path -> true
    property string anchorPath: ""
    property string query: ""
    property var searchItems: []              // recursive results while searching
    property bool showPathBar: true
    property bool showPreview: false
    property bool renameOpen: false           // true while a name is being edited
    property string renamePath: ""
    property bool infoOpen: false
    property string infoPath: ""
    property var infoData: ({})
    property bool goOpen: false               // "Go to Folder…" box
    property bool showHidden: false           // Ctrl+H, like Cmd+Shift+. in Finder
    property var xdg: ({})                    // DESKTOP, DOCUMENTS ... from xdg-user-dir
    property var volumes: []
    readonly property string home: Quickshell.env("HOME")
    readonly property string ops: Quickshell.shellPath("scripts/finder-ops.py")
    readonly property string trashDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/Trash/files"
    readonly property bool isTrash: path === trashDir
    readonly property bool isTagView: path.indexOf("tag:") === 0
    readonly property string tagName: isTagView ? path.substring(4) : ""
    readonly property bool isRecents: path === "recents:" || isTagView   // a virtual folder: no real directory behind it
    readonly property bool isSearch: query.trim().length >= 2

    property string sortKey: "name"           // name | date | size | kind
    property bool sortDesc: false
    property bool quickOpen: false            // Quick Look (Space)

    readonly property var shown: {
        const q = query.trim().toLowerCase();
        let list = isSearch ? searchItems.slice() : items.slice();
        if (q !== "" && !isSearch) list = list.filter(it => it.label.toLowerCase().indexOf(q) >= 0);
        if (picking && pickDirs) list = list.filter(it => it.kind === "dir");
        else if (picking && pickRe) list = list.filter(it => it.kind === "dir" || pickRe.test(it.label));
        const k = sortKey, dir = sortDesc ? -1 : 1;
        list.sort((a, b) => {
            let r = 0;
            if (k === "date") r = a.mtime - b.mtime;
            else if (k === "size") r = a.size - b.size;
            else if (k === "kind") r = a.ktext.localeCompare(b.ktext);
            if (r === 0) r = a.label.toLowerCase().localeCompare(b.label.toLowerCase());
            return r * dir;
        });
        return list;
    }
    function setSort(k) { if (sortKey === k) sortDesc = !sortDesc; else { sortKey = k; sortDesc = (k === "date" || k === "size"); } }

    // ---- palette (macOS light / dark)
    readonly property color cSidebar: MacStyle.sidebar
    readonly property color cContent: MacStyle.window
    readonly property color cToolbar: MacStyle.window
    readonly property color cSep: MacStyle.sep
    readonly property color cText: MacStyle.text
    readonly property color cDim: MacStyle.dim
    readonly property color cBlue: MacStyle.accent
    readonly property color cSelRow: MacStyle.selRow
    readonly property string font: Theme.fontFamily

    // ---- context menu (right click), in English like macOS
    property string dropPath: ""              // folder under the pointer while dragging files
    property string dropPlace: ""             // sidebar place under the pointer
    property string ctxMode: ""               // "" | item | empty | sort | trash
    property real ctxX: 0
    property real ctxY: 0
    property var openWithApps: []
    property bool openWithShown: false
    function q(p) { return "'" + p.replace(/'/g, "'\\''") + "'"; }
    readonly property var selPaths: Object.keys(sel)
    readonly property bool oneImage: selPaths.length === 1 && /\.(png|jpe?g|webp|bmp|gif)$/i.test(selPaths[0])
    readonly property var selItem: selPaths.length === 1 ? (items.find(i => i.path === selPaths[0]) || searchItems.find(i => i.path === selPaths[0]) || null) : null
    function baseName(p) { return p.substring(p.lastIndexOf("/") + 1); }
    function showCtx(mode, x, y) {
        ctxMode = mode; ctxX = x; ctxY = y; openWithShown = false; openWithApps = [];
        if (mode === "item" && selPaths.length === 1) { owProc.command = ["python3", ops, "open-with", selPaths[0]]; owProc.running = false; owProc.running = true; }
    }
    Process {
        id: owProc
        stdout: StdioCollector { onStreamFinished: { try { app.openWithApps = JSON.parse(text).apps; } catch (e) {} } }
    }
    function openSel() {
        for (const it of shown) if (sel[it.path]) openItem(it);
        ctxMode = "";
    }

    // ---- operations engine -------------------------------------------------------------------------------
    property var opQueue: []
    property bool opBusy: false
    property string opLabel: ""
    property real opTotal: 0
    property real opDone: 0
    property var opErrors: []
    property var opCur: null
    property var pendingSelect: []
    property var clip: ({ op: "", paths: [] })       // internal clipboard (copy / cut)
    property var dialog: ({ kind: "" })              // alert | confirm | conflict
    property string alertText: ""

    function runOp(args, label, after) {
        opQueue = opQueue.concat([{ args: args, label: label, after: after || null }]);
        if (!opBusy) nextOp();
    }
    function nextOp() {
        if (!opQueue.length) { opBusy = false; return; }
        const o = opQueue[0]; opQueue = opQueue.slice(1);
        opBusy = true; opCur = o; opLabel = o.label; opTotal = 0; opDone = 0; opErrors = [];
        opProc.command = ["python3", ops].concat(o.args);
        opProc.running = true;
    }
    function opEvent(line) {
        let e; try { e = JSON.parse(line); } catch (x) { return; }
        if (e.ev === "start") opTotal = e.bytes;
        else if (e.ev === "progress") opDone = e.done;
        else if (e.ev === "error") opErrors = opErrors.concat([e]);
        else if (e.ev === "done") {
            const cb = opCur ? opCur.after : null;
            if (e.created && e.created.length) pendingSelect = e.created;
            if (cb) cb(e);
        }
    }
    function opFinished() {
        if (opErrors.length) {
            const lines = opErrors.slice(0, 4).map(x => (x.path ? "“" + baseName(x.path) + "”: " : "") + x.msg);
            if (opErrors.length > 4) lines.push("and " + (opErrors.length - 4) + " more");
            dialog = { kind: "alert", title: "The operation can’t be completed.", message: lines.join("\n") };
        }
        refreshNow();
        nextOp();
    }
    Process {
        id: opProc
        stdout: SplitParser { onRead: line => app.opEvent(line) }
        onExited: app.opFinished()
    }
    function stopOp() { opQueue = []; opProc.signal(15); }

    function refreshNow() { lastJson = ""; lister.running = false; lister.running = true; }

    // copy / move with name-conflict handling (Keep Both / Replace / Stop, like Finder)
    property var xferPending: null
    function transfer(op, dest, srcs) {
        if (!srcs.length) return;
        xferPending = { op: op, dest: dest, srcs: srcs };
        confProc.command = ["python3", ops, "conflicts", dest].concat(srcs);
        confProc.running = false; confProc.running = true;
    }
    Process {
        id: confProc
        stdout: StdioCollector {
            onStreamFinished: {
                let c = []; try { c = JSON.parse(text); } catch (e) {}
                const x = app.xferPending; if (!x) return;
                const real = c.filter(i => !i.same);
                if (real.length) {
                    app.dialog = { kind: "conflict", name: real[0].name, count: real.length, op: x.op };
                } else app.startTransfer("keepboth");
            }
        }
    }
    function startTransfer(policy) {
        const x = xferPending; xferPending = null; dialog = ({ kind: "" });
        if (!x || policy === "stop") return;
        const n = x.srcs.length;
        runOp([x.op, policy, x.dest].concat(x.srcs), (x.op === "move" ? "Moving " : "Copying ") + n + (n === 1 ? " item" : " items"));
    }

    function trashSel(paths) {
        const p = paths || selPaths; if (!p.length) return;
        ctxMode = "";
        runOp(["trash"].concat(p), "Moving to the Trash", null);
        sel = ({});
    }
    function deleteNow(paths) {
        const p = paths || selPaths; if (!p.length) return;
        ctxMode = "";
        dialog = { kind: "confirm", title: "Are you sure you want to permanently erase " + (p.length === 1 ? "“" + baseName(p[0]) + "”" : "these " + p.length + " items") + "?",
                   message: "You can’t undo this action.", ok: "Delete Immediately", destructive: true,
                   run: () => { app.runOp(app.isTrash ? ["delete"].concat(p) : ["delete"].concat(p), "Deleting"); app.sel = ({}); } };
    }
    function emptyTrash() {
        ctxMode = "";
        dialog = { kind: "confirm", title: "Are you sure you want to permanently erase the items in the Trash?", message: "You can’t undo this action.",
                   ok: "Empty Trash", destructive: true, run: () => app.runOp(["empty-trash"], "Emptying the Trash") };
    }
    function putBack() {
        if (!isTrash || !selPaths.length) return;
        ctxMode = "";
        runOp(["restore"].concat(selPaths.map(baseName)), "Putting back");
        sel = ({});
    }
    function copySel(cut) {
        if (!selPaths.length) return;
        ctxMode = "";
        clip = { op: cut ? "move" : "copy", paths: selPaths.slice() };
        const uris = selPaths.map(p => "file://" + p.split("/").map(encodeURIComponent).join("/")).join("\n");
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" | wl-copy -t text/uri-list", "sh", uris]);
    }
    function paste() {
        ctxMode = "";
        if (isTrash || isRecents) return;
        if (clip.paths.length) { transfer(clip.op, path, clip.paths); if (clip.op === "move") clip = ({ op: "", paths: [] }); }
        else { pasteProc.running = false; pasteProc.running = true; }     // files copied by another app
    }
    Process {
        id: pasteProc
        command: ["wl-paste", "-t", "text/uri-list"]
        stdout: StdioCollector {
            onStreamFinished: {
                const ps = text.split("\n").map(l => l.trim()).filter(l => l.indexOf("file://") === 0).map(l => decodeURIComponent(l.substring(7)));
                if (ps.length) app.transfer("copy", app.path, ps);
            }
        }
    }
    function newFolder() {
        if (isTrash || isRecents) return;
        ctxMode = "";
        runOp(["mkdir", path], "New Folder", e => { if (e.created.length) app.afterMkdir = e.created[0]; });
    }
    property string afterMkdir: ""
    function duplicateSel() { if (selPaths.length) { ctxMode = ""; runOp(["duplicate"].concat(selPaths), "Duplicating"); } }
    function aliasSel() { if (selPaths.length) { ctxMode = ""; runOp(["alias"].concat(selPaths), "Making alias"); } }
    readonly property var archiveExt: /\.(zip|tar|tar\.gz|tgz|tar\.bz2|tbz2|tar\.xz|txz)$/i
    function extractSel() { if (selPaths.length) { ctxMode = ""; runOp(["extract", path].concat(selPaths.filter(p => archiveExt.test(p))), "Uncompressing"); } }
    function copyPathSel() {
        if (!selPaths.length) return;
        ctxMode = "";
        Quickshell.execDetached(["sh", "-c", "printf '%s' \"$1\" | wl-copy", "sh", selPaths.join("\n")]);
    }
    function terminalHere() { ctxMode = ""; Quickshell.execDetached(["kitty", "--directory", isRecents || isTrash ? home : path]); }
    function compress() { if (selPaths.length) { ctxMode = ""; runOp(["compress", path].concat(selPaths), "Compressing"); } }
    function newFolderWithSelection() {
        if (!selPaths.length) return;
        ctxMode = "";
        const s = selPaths.slice();
        runOp(["mkdir", path, "New Folder With Items"], "New Folder", e => {
            if (e.created.length) app.transfer("move", e.created[0], s);
        });
    }
    function rotateSel(dir) { if (oneImage) { ctxMode = ""; runOp(["rotate", selPaths[0], dir], "Rotating"); } }
    function commitRename(newName) {
        const p = renamePath; renameOpen = false; renamePath = "";
        winRoot.forceActiveFocus();
        if (p === "" || newName === baseName(p)) return;
        runOp(["rename", p, newName], "Renaming", e => { if (e.created.length) app.pendingSelect = e.created; });
    }

    // ---- navigation
    function go(p, push) {
        if (p === path) return;
        if (push !== false) { backStack = backStack.concat([path]); fwdStack = []; }
        path = p; sel = ({}); items = []; lastJson = ""; query = ""; searchItems = []; renameOpen = false;
        lister.running = false; lister.running = true;
    }
    function goBack() {
        if (!backStack.length) return;
        const p = backStack[backStack.length - 1];
        fwdStack = fwdStack.concat([path]); backStack = backStack.slice(0, -1);
        go(p, false);
    }
    function goFwd() {
        if (!fwdStack.length) return;
        const p = fwdStack[fwdStack.length - 1];
        backStack = backStack.concat([path]); fwdStack = fwdStack.slice(0, -1);
        go(p, false);
    }
    function goUp() { if (isTrash || isRecents) go(home); else if (path !== "/") go(path.substring(0, path.lastIndexOf("/")) || "/"); }
    readonly property var textExt: /\.(txt|md|markdown|rtf|html?|json|ya?ml|toml|ini|conf|cfg|log|csv|xml|py|js|ts|sh|c|h|cpp|rs|go|qml|css|lua|desktop)$/i
    function openItem(it) {
        const p = it.path;
        if (picking) {
            if (it.kind === "dir") go(p);
            else if (!pickDirs && !pickSave) pickDone([p]);
            else if (pickSave) pickName = it.label;
            return;
        }
        if (isTrash && it.kind !== "dir") return;
        if (it.kind === "dir") go(p);
        else if (it.kind === "app") Quickshell.execDetached(["gio", "launch", p]);
        else if (archiveExt.test(p)) { sel = ({}); const s2 = ({}); s2[p] = true; sel = s2; extractSel(); }
        else if (/\.(pdf|jpe?g|png|webp|bmp|gif|tiff?|avif|heic|heif|svg)$/i.test(p)) Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-preview"), p]);
        else if (/\.(mp4|m4v|mov|mkv|webm|avi)$/i.test(p)) Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-photos"), p]);
        else if (textExt.test(p)) Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-textedit"), p]);
        else Quickshell.execDetached(["xdg-open", p]);
    }
    function openWith(id) {
        ctxMode = "";
        if (id === "ishell:preview") Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-preview")].concat(selPaths));
        else if (id === "ishell:textedit") Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-textedit")].concat(selPaths));
        else if (id === "ishell:photos") Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-photos"), selPaths[0]]);
        else Quickshell.execDetached(["gio", "launch", "/usr/share/applications/" + id].concat(selPaths));
    }
    function select(p, add) {
        const s = add ? Object.assign({}, sel) : ({});
        if (add && s[p]) delete s[p]; else s[p] = true;
        sel = s; anchorPath = p;
    }
    function selectRange(p) {
        const a = shown.findIndex(i => i.path === anchorPath), b = shown.findIndex(i => i.path === p);
        if (a < 0 || b < 0) { select(p, false); return; }
        const s = ({});
        for (let i = Math.min(a, b); i <= Math.max(a, b); i++) s[shown[i].path] = true;
        sel = s;
    }
    function clickSelect(p, mods) {
        if (mods & Qt.ShiftModifier) selectRange(p);
        else select(p, (mods & Qt.ControlModifier) !== 0);
    }
    function moveSel(dx, dy, cols, extend) {
        if (!shown.length) return;
        let i = shown.findIndex(it => sel[it.path]);
        if (i < 0) { select(shown[0].path, false); return; }
        let last = i; for (let k = 0; k < shown.length; k++) if (sel[shown[k].path]) last = k;
        const n = Math.max(0, Math.min(shown.length - 1, (dy > 0 || dx > 0 ? last : i) + dx + dy * cols));
        if (extend) selectRange(shown[n].path); else select(shown[n].path, false);
    }
    function dateText(t) {
        if (!t) return "--";
        const d = new Date(t * 1000), now = new Date();
        const hm = Qt.formatDateTime(d, "HH:mm");
        const day = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
        const diff = Math.round((day(now) - day(d)) / 86400000);
        if (diff === 0) return "Today at " + hm;
        if (diff === 1) return "Yesterday at " + hm;
        return Qt.formatDateTime(d, "d MMMM yyyy") + " at " + hm;
    }
    function sizeText(n) {
        if (n < 0) return "--";
        if (n < 1000) return n + " bytes";
        const u = ["KB", "MB", "GB", "TB"]; let v = n / 1000, i = 0;
        while (v >= 1000 && i < 3) { v /= 1000; i++; }
        return v.toFixed(v < 10 ? 1 : 0) + " " + u[i];
    }
    // path bar shows the path of the selected item (Finder), else the current folder
    readonly property string barPath: selPaths.length === 1 && !isTrash && !isRecents ? selPaths[0] : path
    readonly property var crumbs: {
        if (isTagView) return [{ name: tagLabel(tagName), path: path, disk: false, trash: false }];
        if (isRecents) return [{ name: "Recents", path: "recents:", disk: false, trash: false }];
        if (isTrash) return [{ name: "Trash", path: trashDir, disk: false, trash: true }];
        const parts = barPath.split("/").filter(x => x !== "");
        const out = [{ name: "Macintosh HD", path: "/", disk: true }];
        let acc = "";
        for (const p of parts) { acc += "/" + p; out.push({ name: p, path: acc, disk: false }); }
        return out;
    }
    // the folder chain shown in Columns view always follows the folder, not the selected file
    readonly property var folderCrumbs: {
        if (isTrash || isRecents) return crumbs;
        const parts = path.split("/").filter(x => x !== "");
        const out = [{ name: "Macintosh HD", path: "/", disk: true }];
        let acc = "";
        for (const p of parts) { acc += "/" + p; out.push({ name: p, path: acc, disk: false }); }
        return out;
    }
    readonly property string title: picking && pickTitle !== "" ? pickTitle : isTagView ? tagLabel(tagName) : isRecents ? "Recents" : isTrash ? "Trash" : path === "/" ? "Macintosh HD" : path.substring(path.lastIndexOf("/") + 1)

    // sidebar rows; a row with `head` is a section title
    readonly property var places: {
        const l = [
            { name: "Recents", icon: "clock", path: "recents:" },
            { name: "Shared", icon: "folder.badge.person.crop", path: xdg.PUBLICSHARE || home + "/Public" },
            { head: "Favorites" },
            { name: "Applications", icon: "square.grid.2x2", path: home + "/Applications" },
            { name: baseName(xdg.DESKTOP || home + "/Desktop"), icon: "menubar.dock.rectangle", path: xdg.DESKTOP || home + "/Desktop" },
            { name: baseName(xdg.DOCUMENTS || home + "/Documents"), icon: "document", path: xdg.DOCUMENTS || home + "/Documents" },
            { name: baseName(xdg.DOWNLOAD || home + "/Downloads"), icon: "arrow.down.circle", path: xdg.DOWNLOAD || home + "/Downloads" },
            { name: baseName(xdg.PICTURES || home + "/Pictures"), icon: "photo", path: xdg.PICTURES || home + "/Pictures" },
            { head: "Locations" },
            { name: home.substring(home.lastIndexOf("/") + 1), icon: "house", path: home },
            { name: "Macintosh HD", icon: "internaldrive", path: "/" }
        ];
        for (const v of volumes) l.push({ name: v.name, icon: "externaldrive", path: v.path });
        l.push({ name: "Trash", icon: "trash", path: trashDir });
        l.push({ head: "Tags" });
        for (const t of MacStyle.tagColors) l.push({ name: tagLabel(t[0]), tag: t[1], tagId: t[0], path: "tag:" + t[0] });
        return l;
    }
    function rowH(pr) { return pr.head !== undefined ? (pr.head === "Favorites" ? 30 : pr.head === "Locations" || pr.head === "Tags" ? 32 : 18) : 32; }

    // ---- menu bar bridge: iShell's bar menus (File, Edit, View, Go…) drive this app over IPC and read its state from a file
    function writeState() {
        if (!stateFile.path) return;
        stateFile.setText(JSON.stringify({ view: view, showHidden: showHidden, showPathBar: showPathBar, showPreview: showPreview, path: path, sortKey: sortKey }));
    }
    onViewChanged: writeState()
    onSortKeyChanged: writeState()
    onShowHiddenChanged: writeState()
    onShowPathBarChanged: writeState()
    onShowPreviewChanged: writeState()
    onPathChanged: writeState()
    FileView { id: stateFile; path: Quickshell.env("XDG_RUNTIME_DIR") + "/ishell-finder-state.json" }
    function startRename() {
        if (selPaths.length !== 1 || isTrash) return;
        renamePath = selPaths[0]; ctxMode = ""; renameOpen = true;
    }
    function startInfo() {
        if (selPaths.length < 1) return;
        infoPath = selPaths[0]; ctxMode = ""; infoData = ({}); infoOpen = true;
        infoProc.command = ["python3", ops, "info", infoPath];
        infoProc.running = false; infoProc.running = true;
    }
    Process {
        id: infoProc
        stdout: StdioCollector { onStreamFinished: { try { app.infoData = JSON.parse(text); } catch (e) { app.infoData = ({}); } } }
    }
    function quickLook() {
        if (quickOpen) { quickOpen = false; return; }
        if (selPaths.length) { ctxMode = ""; quickOpen = true; }
    }
    // ---- thumbnails: a PDF shows its first page, a video a frame (made by scripts/finder-ops.py thumbs, cached by path + mtime)
    property var thumbCache: ({})
    property var thumbAsked: ({})
    function requestThumbs(arr) {
        const want = arr.filter(i => i.kind === "file" && !thumbCache[i.path] && !thumbAsked[i.path] && /\.(pdf|mp4|m4v|mov|mkv|webm|avi)$/i.test(i.path)).slice(0, 30).map(i => i.path);
        if (!want.length || thumbProc.running) return;
        const asked = Object.assign({}, thumbAsked); for (const p of want) asked[p] = true; thumbAsked = asked;
        thumbProc.command = ["python3", ops, "thumbs"].concat(want);
        thumbProc.running = true;
    }
    Process {
        id: thumbProc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const m = JSON.parse(text);
                    if (Object.keys(m).length) { app.thumbCache = Object.assign({}, app.thumbCache, m); app.items = app.items.map(i => m[i.path] ? Object.assign({}, i, { thumb: m[i.path] }) : i); }
                } catch (e) {}
            }
        }
    }

    // ---- tags (the colour dots): stored on the file itself (xattr user.xdg.tags) and in an index, see scripts/ishell_tags.py
    function tagLabel(id) { const n = Settings.tagNames ? Settings.tagNames[id] : ""; return n ? n : id; }
    property string renamingTag: ""          // the tag whose name is being edited in the sidebar
    property string ctxTag: ""               // the tag under a right click in the sidebar
    function setTagName(id, name) { Settings.set("tags.names." + id, name.trim()); renamingTag = ""; winRoot.forceActiveFocus(); }
    function itemFor(p) { return items.find(i => i.path === p) || searchItems.find(i => i.path === p) || null; }
    function selHasTag(name) {
        if (!selPaths.length) return false;
        return selPaths.every(p => { const it = itemFor(p); return it && (it.tags || []).indexOf(name) >= 0; });
    }
    readonly property bool selAnyTag: selPaths.some(p => { const it = itemFor(p); return it && (it.tags || []).length > 0; })
    function toggleTag(name) {
        if (!selPaths.length || isTrash) return;
        tagProc.command = ["python3", ops, "tag", name, selHasTag(name) ? "off" : "on"].concat(selPaths);
        tagProc.running = false; tagProc.running = true;
    }
    function clearTags() {
        if (!selPaths.length || isTrash) return;
        tagProc.command = ["python3", ops, "untag-all"].concat(selPaths);
        tagProc.running = false; tagProc.running = true;
    }
    Process { id: tagProc; onExited: { app.refreshNow(); if (app.searchItems.length) searchDebounce.restart(); } }
    property bool tagMenuOpen: false
    function selectAll() { const s = ({}); for (const it of shown) s[it.path] = true; sel = s; }
    IpcHandler {
        target: "finder"
        enabled: !app.picking
        function newFolder(): void { app.newFolder(); }
        function newFolderWithSelection(): void { app.newFolderWithSelection(); }
        function openSelection(): void { app.openSel(); }
        function trash(): void { app.trashSel(); }
        function deleteNow(): void { app.deleteNow(); }
        function emptyTrash(): void { app.emptyTrash(); }
        function putBack(): void { app.putBack(); }
        function duplicate(): void { app.duplicateSel(); }
        function makeAlias(): void { app.aliasSel(); }
        function copy(): void { app.copySel(false); }
        function cut(): void { app.copySel(true); }
        function paste(): void { app.paste(); }
        function selectAll(): void { app.selectAll(); }
        function tag(name: string): void { app.toggleTag(name); }
        function clearTags(): void { app.clearTags(); }
        function uncompress(): void { app.extractSel(); }
        function rename(): void { app.startRename(); }
        function compress(): void { app.compress(); }
        function quickLook(): void { app.quickLook(); }
        function setSort(k: string): void { app.setSort(k); }
        function getInfo(): void { app.startInfo(); }
        function back(): void { app.goBack(); }
        function forward(): void { app.goFwd(); }
        function up(): void { app.goUp(); }
        function show(): void { app.winVisible = true; }
        function ping(): void { }
        function goTo(p: string): void { app.winVisible = true; app.go(p); }
        function goToFolder(): void { app.goOpen = true; }
        function goPlace(n: string): void {
            const m = ({ documents: app.xdg.DOCUMENTS, desktop: app.xdg.DESKTOP, downloads: app.xdg.DOWNLOAD, movies: app.xdg.VIDEOS,
                         music: app.xdg.MUSIC, pictures: app.xdg.PICTURES, home: app.home, computer: "/", recents: "recents:", trash: app.trashDir,
                         applications: app.home + "/Applications" });
            if (m[n]) app.go(m[n]);
        }
        function setView(v: string): void { app.view = v; }
        function toggleHidden(): void { app.toggleHidden(); }
        function togglePathBar(): void { app.showPathBar = !app.showPathBar; }
        function togglePreview(): void { app.showPreview = !app.showPreview; }
        function find(): void { searchIn.forceActiveFocus(); }
        function closeWindow(): void { app.leave(); }
    }
    IpcHandler {
        target: "finder.pick"
        function start(out: string, multi: string, dirs: string, title: string, label: string): void { app.pickOutResident = true; app.startPick(out, multi === "1", dirs === "1", title, label); }
    }

    // harness-only IPC (screen harness, tests/harness): not registered in the normal app
    IpcHandler {
        target: "finder.test"
        enabled: !!Quickshell.env("ISHELL_HARNESS")
        // screen harness (tests/harness): grab the window content / select by name / dump a few facts
        function shot(p: string): void { winRoot.grabToImage(r => r.saveToFile(p)); }
        function selectName(n: string): void { const s = ({}); for (const n1 of n.split("|")) { const it = app.shown.find(i => i.label === n1); if (it) s[it.path] = true; } app.sel = s; }
        function typeSearch(t: string): void { searchIn.text = t; }
        function state(): string { return JSON.stringify({ path: app.path, n: app.shown.length, sel: app.selPaths, busy: app.opBusy, dialog: app.dialog.kind, clip: app.clip, errors: app.opErrors.length, rename: app.renamePath, query: app.query, isSearch: app.isSearch, si: app.searchItems.length, running: searchProc.running }); }
        function confirmDialog(): void { const r = app.dialog.run; app.dialog = ({ kind: "" }); if (r) r(); }
        function conflictChoice(p: string): void { app.startTransfer(p); }
        function commitRename(n: string): void { app.commitRename(n); }
        function setTagName(id: string, n: string): void { app.setTagName(id, n); }
        function startTagRename(id: string): void { app.renamingTag = id; }
    }

    // ---- data
    Process {
        id: lister
        command: app.isTrash ? ["python3", app.ops, "trash-list"]
               : app.isTagView ? ["python3", app.ops, "tag-items", app.tagName]
               : app.isRecents ? ["python3", app.ops, "recents"]
               : ["python3", Quickshell.shellPath("scripts/desktop-items.py"), app.path, app.showHidden ? "1" : "0"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === "" || text === app.lastJson) return;
                app.lastJson = text;
                try {
                    let arr = JSON.parse(text);
                    if (app.isTrash) arr = arr.map(t => ({ name: t.name, path: t.path, kind: t.kind, label: t.name, icon: "", size: t.size, mtime: t.mtime,
                                                           ktext: t.kind === "dir" ? "Folder" : "Document", hidden: false, orig: t.orig, tags: [] }));
                    arr.forEach(i => { const t = app.thumbCache[i.path]; if (t) i.thumb = t; });
                    app.requestThumbs(arr);
                    app.items = arr;
                    if (app.pendingSelect.length) {
                        const s = ({});
                        for (const p of app.pendingSelect) if (arr.some(i => i.path === p)) s[p] = true;
                        const had = Object.keys(s).length > 0;
                        app.pendingSelect = [];
                        if (had) { app.sel = s; if (app.afterMkdir !== "" && s[app.afterMkdir]) { app.afterMkdir = ""; app.startRename(); } }
                    }
                } catch (e) {}
            }
        }
    }
    Timer { interval: 2000; running: app.winVisible; repeat: true; onTriggered: lister.running = true }
    onWinVisibleChanged: if (winVisible) { lister.running = true; volProc.running = true; }
    function toggleHidden() { showHidden = !showHidden; lastJson = ""; lister.running = false; lister.running = true; }
    Process {
        id: dirs
        command: ["sh", "-c", "for d in DESKTOP DOCUMENTS DOWNLOAD VIDEOS MUSIC PICTURES PUBLICSHARE; do echo \"$d=$(xdg-user-dir $d)\"; done"]
        stdout: StdioCollector {
            onStreamFinished: {
                const o = ({});
                for (const l of text.split("\n")) { const i = l.indexOf("="); if (i > 0) o[l.substring(0, i)] = l.substring(i + 1); }
                app.xdg = o;
            }
        }
    }
    Process {
        id: volProc
        command: ["python3", app.ops, "volumes"]
        stdout: StdioCollector { onStreamFinished: { try { app.volumes = JSON.parse(text); } catch (e) {} } }
    }
    Timer { interval: 5000; running: app.winVisible; repeat: true; onTriggered: volProc.running = true }
    // recursive search ("This Folder"): starts after a short pause so typing stays smooth
    Timer { id: searchDebounce; interval: 350; onTriggered: { if (app.query.trim().length >= 2) { searchProc.command = ["python3", app.ops, "search-items", app.isRecents || app.isTrash ? app.home : app.path, app.query.trim()]; searchProc.running = false; searchProc.running = true; } } }
    onQueryChanged: { if (query.trim().length >= 2) searchDebounce.restart(); else searchItems = []; }
    Process {
        id: searchProc
        stdout: StdioCollector { onStreamFinished: { try { app.searchItems = JSON.parse(text); } catch (e) {} } }
    }
    Process {
        id: rule
        command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.ishell.finder)$\" }, float = true, center = true, size = { 1000, 640 } })"]
    }
    Component.onCompleted: {
        if (picking) showPathBar = false;
        if (picking && pickSave === false && pickDirs === false) view = "list";
        dirs.running = true; lister.running = true; volProc.running = true;
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("ISHELL_HARNESS")) rule.running = true;
    }

    FloatingWindow {
        title: app.title
        implicitWidth: 1000; implicitHeight: 640
        color: app.cContent
        visible: app.winVisible
        onClosed: { if (app.picking) app.cancelPick(); else if (app.resident) app.winVisible = false; else Qt.quit(); }

        Item {
            id: winRoot
            anchors.fill: parent
            focus: true
            Rectangle { anchors.fill: parent; color: app.cContent; z: -10 }
            Component.onCompleted: forceActiveFocus()
            Timer {   // harness: ISHELL_SHOT=<png> saves the window after a delay and quits
                interval: parseInt(Quickshell.env("ISHELL_SHOT_DELAY") || "1500"); running: !!Quickshell.env("ISHELL_SHOT")
                onTriggered: {
                    const v = Quickshell.env("ISHELL_FINDER_VIEW"); if (v) app.view = v;
                    const s = Quickshell.env("ISHELL_FINDER_SELECT"); if (s) { const m = ({}); for (const n of s.split("|")) { const it = app.shown.find(i => i.label === n); if (it) m[it.path] = true; } app.sel = m; }
                    if (Quickshell.env("ISHELL_FINDER_PREVIEW") === "1") app.showPreview = true;
                    grabDelay.start();
                }
            }
            Timer { id: grabDelay; interval: 500; onTriggered: winRoot.grabToImage(r => { r.saveToFile(Quickshell.env("ISHELL_SHOT")); Qt.quit(); }) }
            readonly property int gridCols: Math.max(1, Math.floor(grid.width / grid.cellWidth))
            Keys.onPressed: e => {
                const ctrl = (e.modifiers & Qt.ControlModifier) !== 0, shift = (e.modifiers & Qt.ShiftModifier) !== 0, alt = (e.modifiers & Qt.AltModifier) !== 0;
                if (app.dialog.kind !== "") {
                    if (e.key === Qt.Key_Escape) { app.dialog = ({ kind: "" }); app.xferPending = null; e.accepted = true; }
                    return;
                }
                if (ctrl && e.key === Qt.Key_H) { app.toggleHidden(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_C) { app.copySel(false); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_X) { app.copySel(true); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_V) { app.paste(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_A) { app.selectAll(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_D) { app.duplicateSel(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_F) { searchIn.forceActiveFocus(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_N && shift) { app.newFolder(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_I) { app.startInfo(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_O) { app.openSel(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_Down) { app.openSel(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_Backspace) { app.trashSel(); e.accepted = true; }
                else if (ctrl && e.key >= Qt.Key_1 && e.key <= Qt.Key_4) { app.view = ["icons", "list", "columns", "gallery"][e.key - Qt.Key_1]; e.accepted = true; }
                else if (e.key === Qt.Key_Delete && shift) { app.deleteNow(); e.accepted = true; }
                else if (e.key === Qt.Key_Delete) { app.trashSel(); e.accepted = true; }
                else if (e.key === Qt.Key_Space && !app.goOpen && !app.renameOpen) { app.quickLook(); e.accepted = true; }
                else if (e.key === Qt.Key_Escape && app.quickOpen) { app.quickOpen = false; e.accepted = true; }
                else if (e.key === Qt.Key_Escape && app.ctxMode !== "") { app.ctxMode = ""; e.accepted = true; }
                else if (e.key === Qt.Key_F2 || ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && !ctrl)) { app.startRename(); e.accepted = true; }
                else if (e.key === Qt.Key_Backspace || (e.key === Qt.Key_Left && alt)) { app.goBack(); e.accepted = true; }
                else if (e.key === Qt.Key_Right && alt) { app.goFwd(); e.accepted = true; }
                else if (e.key === Qt.Key_Up && alt) { app.goUp(); e.accepted = true; }
                else if (e.key === Qt.Key_Left) { app.moveSel(-1, 0, 1, shift); e.accepted = true; }
                else if (e.key === Qt.Key_Right) { app.moveSel(1, 0, 1, shift); e.accepted = true; }
                else if (e.key === Qt.Key_Up) { app.moveSel(0, -1, app.view === "icons" ? winRoot.gridCols : 1, shift); e.accepted = true; }
                else if (e.key === Qt.Key_Down) { app.moveSel(0, 1, app.view === "icons" ? winRoot.gridCols : 1, shift); e.accepted = true; }
            }

            // ============================================================ sidebar (macOS 27: flush to the window edge)
            Rectangle {
                id: side
                x: 0; y: 0; width: 244; height: parent.height
                color: app.cSidebar
                clip: true
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: app.cSep }

                Flickable {
                    anchors { fill: parent; topMargin: 44 }
                    contentHeight: sideCol.height + 12; clip: true; boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: sideCol
                        x: 10; y: 0; width: parent.width - 20
                        Repeater {
                            model: app.places
                            delegate: Item {
                                id: prow
                                required property var modelData
                                width: parent.width
                                height: app.rowH(modelData)
                                readonly property bool current: modelData.path !== undefined && modelData.path === app.path
                                Text {
                                    visible: prow.modelData.head !== undefined
                                    x: 8; anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                                    text: prow.modelData.head || ""
                                    color: app.cDim; font.family: app.font; font.pixelSize: 11; font.weight: Font.DemiBold
                                }
                                Rectangle {
                                    visible: prow.modelData.head === undefined
                                    anchors.fill: parent; radius: 16
                                    color: app.dropPlace === prow.modelData.path ? Qt.rgba(0.04, 0.52, 1, 0.45) : prow.current ? MacStyle.sidebarSel : (pma.containsMouse && prow.modelData.path !== undefined ? MacStyle.sidebarHover : "transparent")
                                }
                                MacIcon {
                                    visible: prow.modelData.head === undefined && !prow.modelData.png && !prow.modelData.tag && prow.modelData.icon !== ""
                                    x: 14; anchors.verticalCenter: parent.verticalCenter
                                    symbol: prow.modelData.icon || ""; size: 16
                                    color: prow.current ? app.cBlue : MacStyle.icon
                                }
                                Impl.IconImage {
                                    visible: !!prow.modelData.png
                                    x: 14; anchors.verticalCenter: parent.verticalCenter; width: 16; height: 16
                                    source: prow.modelData.png ? Qt.resolvedUrl(prow.modelData.png) : ""; sourceSize: Qt.size(40, 40)
                                    color: prow.current ? app.cBlue : MacStyle.icon
                                }
                                Rectangle {   // tag dot
                                    visible: !!prow.modelData.tag
                                    x: 17; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6
                                    color: prow.modelData.tag || "transparent"
                                }
                                Rectangle {   // inline rename of a tag
                                    visible: !!prow.modelData.tagId && app.renamingTag === prow.modelData.tagId
                                    x: 36; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 44; height: 24; radius: 6
                                    color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.12) : "#ffffff"; border.width: 2; border.color: MacStyle.accent
                                    TextInput {
                                        id: tagEdit
                                        anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                        verticalAlignment: TextInput.AlignVCenter; clip: true
                                        color: app.cText; font.family: app.font; font.pixelSize: 13; selectionColor: MacStyle.accent
                                        text: prow.modelData.name || ""
                                        onVisibleChanged: if (visible) { forceActiveFocus(); selectAll(); }
                                        onAccepted: app.setTagName(prow.modelData.tagId, text)
                                        Keys.onEscapePressed: { app.renamingTag = ""; winRoot.forceActiveFocus(); }
                                        onActiveFocusChanged: if (!activeFocus && app.renamingTag === prow.modelData.tagId) app.setTagName(prow.modelData.tagId, text)
                                    }
                                }
                                Text {
                                    visible: prow.modelData.head === undefined && !(!!prow.modelData.tagId && app.renamingTag === prow.modelData.tagId)
                                    x: 40; anchors.verticalCenter: parent.verticalCenter
                                    text: prow.modelData.name || ""
                                    color: prow.current ? app.cBlue : app.cText; font.family: app.font; font.pixelSize: 13
                                }
                                MouseArea {
                                    id: pma
                                    anchors.fill: parent; hoverEnabled: true
                                    enabled: prow.modelData.head === undefined && prow.modelData.path !== undefined
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onClicked: mouse => {
                                        if (mouse.button === Qt.RightButton && prow.modelData.path === app.trashDir) {
                                            const p = mapToItem(winRoot, mouse.x, mouse.y); app.showCtx("trash", p.x, p.y);
                                        } else if (mouse.button === Qt.RightButton && prow.modelData.tagId) {
                                            const p = mapToItem(winRoot, mouse.x, mouse.y); app.ctxTag = prow.modelData.tagId; app.showCtx("tagrow", p.x, p.y);
                                        } else if (mouse.button === Qt.LeftButton) app.go(prow.modelData.path);
                                    }
                                    onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton && prow.modelData.tagId) { app.go(prow.modelData.path); app.renamingTag = prow.modelData.tagId; } }
                                }
                            }
                        }
                    }
                }
            }

            // ============================================================ main column
            Item {
                id: mainCol
                x: side.x + side.width; width: parent.width - x; height: parent.height

                // ---- toolbar: macOS 27 kit, XL size: capsules 36 high, 28x28 buttons in groups, 32x28 segments, search 159x36
                Item {
                    id: bar
                    width: parent.width; height: 52
                    // back / forward
                    MacCapsule {
                        id: navCap
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        width: 73
                        Repeater {
                            model: [{ ic: "chevron.left", en: app.backStack.length > 0, act: 0 },
                                    { ic: "chevron.right", en: app.fwdStack.length > 0, act: 1 }]
                            delegate: MacIconButton {
                                required property var modelData
                                required property int index
                                x: 4 + index * 37; y: 4; width: 28; height: 28
                                symbol: modelData.ic; iconSize: 13; active: modelData.en
                                onClicked: modelData.act === 0 ? app.goBack() : app.goFwd()
                            }
                        }
                    }
                    // title
                    Text {
                        x: navCap.x + navCap.width + 14; anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(40, Math.min(implicitWidth, rightRow.x - x - 12))
                        text: app.title; color: app.cText; elide: Text.ElideRight
                        font.family: app.font; font.pixelSize: 15; font.weight: Font.DemiBold
                    }

                    // right side, right to left in the kit's order: view, group, share + tags, action, search
                    Row {
                        id: rightRow
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        spacing: 8

                        MacCapsule {   // view switch: 4 segments of 32x28, pad 4
                            width: 142
                            Repeater {
                                model: [{ id: "icons", ic: "square.grid.2x2" }, { id: "list", ic: "list.bullet" },
                                        { id: "columns", ic: "rectangle.split.3x1" }, { id: "gallery", ic: "rectangle.grid.1x2" }]
                                delegate: MacIconButton {
                                    required property var modelData
                                    required property int index
                                    x: 4 + index * 34; y: 4; width: 32; height: 28
                                    symbol: modelData.ic; selected: app.view === modelData.id; iconSize: 15
                                    onClicked: app.view = modelData.id
                                    tip: modelData.id
                                }
                            }
                        }
                        MacCapsule {   // sort (group) pull-down 50x36
                            width: 50
                            MacIconButton {
                                x: 0; y: 4; width: 50; height: 28; symbol: "square.grid.3x3"; chevron: true; iconSize: 17
                                onClicked: mouse => { const p = mapToItem(winRoot, 0, 40); app.showCtx("sort", p.x - 90, p.y); }
                            }
                        }
                        MacCapsule {   // share + tags (2 buttons): Linux has neither, shown dim like Finder's disabled state
                            width: 73
                            Repeater {
                                model: ["square.and.arrow.up", "tag"]
                                delegate: MacIconButton {
                                    required property string modelData
                                    required property int index
                                    x: 4 + index * 37; y: 4; width: 28; height: 28
                                    symbol: modelData
                                    active: index === 1 && app.selPaths.length > 0 && !app.isTrash   // Share has no Linux equivalent; Tags is live
                                    onClicked: { const p = mapToItem(winRoot, 0, height + 6); app.showCtx("tags", p.x - 150, p.y); }
                                }
                            }
                        }
                        MacCapsule {   // action (pull-down 50x36): opens the context menu for the selection
                            width: 50
                            MacIconButton {
                                x: 0; y: 4; width: 50; height: 28; symbol: "ellipsis.circle"; chevron: true; iconSize: 17
                                onClicked: mouse => { const p = mapToItem(winRoot, 0, 40); app.showCtx(app.isTrash ? "trash" : (app.selPaths.length ? "item" : "empty"), p.x - 150, p.y); }
                            }
                        }
                        MacCapsule {   // Empty (Trash only)
                            visible: app.isTrash
                            width: 64
                            MacPush { anchors.centerIn: parent; text: "Empty"; width: 56; height: 28; onClicked: app.emptyTrash() }
                        }
                        MacCapsule {   // search 159x36, pad 10, gap 6
                            id: searchBox
                            width: searchIn.activeFocus || searchIn.text !== "" ? 220 : 159
                            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                            MacIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: "magnifyingglass"; size: 15; color: MacStyle.dim }
                            TextInput {
                                id: searchIn
                                anchors { left: parent.left; leftMargin: 32; right: clearBtn.left; rightMargin: 4; verticalCenter: parent.verticalCenter }
                                color: app.cText; font.family: app.font; font.pixelSize: 13; clip: true
                                selectionColor: app.cBlue
                                onTextChanged: app.query = text
                                Keys.onEscapePressed: { text = ""; winRoot.forceActiveFocus(); }
                                Text { visible: !searchIn.text; text: "Search"; color: app.cDim; font: searchIn.font }
                            }
                            MacIconButton {
                                id: clearBtn
                                visible: searchIn.text !== ""
                                anchors { right: parent.right; rightMargin: 6; verticalCenter: parent.verticalCenter }
                                width: 22; height: 22; symbol: "xmark"; iconSize: 9
                                onClicked: { searchIn.text = ""; winRoot.forceActiveFocus(); }
                            }
                        }
                    }
                }
                Rectangle {   // scroll edge effect under the toolbar (the kit draws a soft edge, no hairline)
                    y: bar.height; width: parent.width; height: 10; z: 3
                    gradient: Gradient { GradientStop { position: 0; color: MacStyle.dark ? Qt.rgba(0, 0, 0, 0.28) : Qt.rgba(0, 0, 0, 0.06) } GradientStop { position: 1; color: "transparent" } }
                }

                // ---- content
                Item {
                    id: content
                    y: bar.height + 1; width: parent.width - (previewPane.visible ? previewPane.width : 0)
                    height: parent.height - bar.height - 1 - (app.showPathBar ? 28 : 0) - app.pickBarH

                    // one mouse area over both views: it hit-tests the items itself, so a press on the background
                    // can start the rubber band (a GridView / ListView underneath would take the drag to scroll)
                    MouseArea {
                        id: hit
                        z: 5; anchors.fill: parent
                        enabled: app.view === "icons" || app.view === "list"
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        property real bx: 0
                        property real by: 0
                        property real cx: 0
                        property real cy: 0
                        property bool band: false
                        property var baseSel: ({})
                        property int pressIdx: -1
                        property real px: 0
                        property real py: 0
                        property bool drag: false
                        property bool copyDrag: false
                        property real gx: 0
                        property real gy: 0
                        property bool extStarted: false     // the drag left the window: a system drag is running (files go to another app)

                        // the pointer left the window while dragging files: hand over to a real Wayland drag, so the files can be dropped
                        // into another app or another Finder window (text/uri-list). Inside the window the own drag above keeps working.
                        function maybeExternal(mx, my) {
                            if (extStarted || !app.selPaths.length || app.isTrash) return;
                            const p = mapToItem(winRoot, mx, my);
                            if (p.x >= 0 && p.y >= 0 && p.x <= winRoot.width && p.y <= winRoot.height) return;
                            extStarted = true;
                            const paths = app.selPaths.slice(), copy = copyDrag;
                            drag = false; app.dropPath = ""; app.dropPlace = "";
                            dragIcon.grabToImage(r => {
                                const f = (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/ishell-finder-drag.png";
                                if (r.saveToFile(f)) { extDrag.Drag.imageSource = "file://" + f; extDrag.Drag.hotSpot = Qt.point(24, 24); }
                                extDrag.begin(paths, copy);
                            });
                        }

                        function updateTarget(mx, my) {
                            const p = mapToItem(winRoot, mx, my);
                            let t = "", pl = "";
                            if (p.x < side.x + side.width) {
                                let yy = side.y + 44 - 0;
                                for (const pr of app.places) {
                                    const h = app.rowH(pr);
                                    if (p.y >= yy && p.y < yy + h) { if (pr.head === undefined && pr.path !== undefined && pr.path !== "recents:") pl = pr.path; break; }
                                    yy += h;
                                }
                            } else {
                                const i = indexAt(mx, my);
                                if (i >= 0 && app.shown[i].kind === "dir" && !app.sel[app.shown[i].path]) t = app.shown[i].path;
                            }
                            app.dropPath = t; app.dropPlace = pl;
                        }
                        readonly property int cols: Math.max(1, Math.floor(grid.width / grid.cellWidth))

                        function indexAt(x, y) {
                            const n = app.shown.length;
                            if (app.view === "icons") {
                                const lx = x - grid.x, ly = y - grid.y + grid.contentY;
                                if (lx < 0 || ly < 0) return -1;
                                const c = Math.floor(lx / grid.cellWidth), r = Math.floor(ly / grid.cellHeight);
                                if (c >= cols) return -1;
                                const i = r * cols + c, xin = lx - c * grid.cellWidth, yin = ly - r * grid.cellHeight;
                                return i < n && xin >= 18 && xin <= 94 && yin <= 100 ? i : -1;
                            }
                            const ly = y - 27 + list.contentY;
                            if (y < 27 || ly < 0) return -1;
                            const i = Math.floor(ly / 26);
                            return i < n ? i : -1;
                        }
                        function selectBand(additive) {
                            const x1 = Math.min(bx, cx), x2 = Math.max(bx, cx), y1 = Math.min(by, cy), y2 = Math.max(by, cy);
                            const s = Object.assign({}, additive ? baseSel : ({}));
                            for (let i = 0; i < app.shown.length; i++) {
                                let l, t, r, b;
                                if (app.view === "icons") {
                                    const c = i % cols, row = Math.floor(i / cols);
                                    l = grid.x + c * grid.cellWidth + 18; t = grid.y + row * grid.cellHeight - grid.contentY;
                                    r = l + 76; b = t + 100;
                                } else {
                                    l = 0; r = width; t = 27 + i * 26 - list.contentY; b = t + 26;
                                }
                                if (r >= x1 && l <= x2 && b >= y1 && t <= y2) s[app.shown[i].path] = true;
                            }
                            app.sel = s;
                        }

                        onPressed: mouse => {
                            winRoot.forceActiveFocus();
                            if (app.renameOpen) app.renameOpen = false;
                            const i = indexAt(mouse.x, mouse.y);
                            const add = (mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0;
                            if (mouse.button === Qt.RightButton) {
                                const p = mapToItem(winRoot, mouse.x, mouse.y);
                                if (i >= 0) { if (!app.sel[app.shown[i].path]) app.select(app.shown[i].path, false); app.showCtx(app.isTrash ? "trash" : "item", p.x, p.y); }
                                else { app.sel = ({}); app.showCtx(app.isTrash ? "trash" : "empty", p.x, p.y); }
                                return;
                            }
                            app.ctxMode = "";
                            if (i >= 0) {
                                band = false; pressIdx = i; px = mouse.x; py = mouse.y; drag = false;
                                if (!app.sel[app.shown[i].path] || add) app.clickSelect(app.shown[i].path, mouse.modifiers);
                            }
                            else {
                                baseSel = add ? Object.assign({}, app.sel) : ({});
                                if (!add) app.sel = ({});
                                bx = mouse.x; by = mouse.y; cx = bx; cy = by; band = true;
                            }
                        }
                        onPositionChanged: mouse => {
                            if (pressIdx >= 0 && (mouse.buttons & Qt.LeftButton)) {
                                if (!drag && Math.hypot(mouse.x - px, mouse.y - py) > 6) drag = true;
                                if (drag) { gx = mouse.x; gy = mouse.y; copyDrag = (mouse.modifiers & Qt.ControlModifier) !== 0; updateTarget(mouse.x, mouse.y); maybeExternal(mouse.x, mouse.y); }
                                return;
                            }
                            if (!band) return;
                            cx = mouse.x; cy = mouse.y;
                            selectBand((mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier)) !== 0);
                        }
                        onReleased: {
                            if (drag) {
                                const dest = app.dropPath !== "" ? app.dropPath : app.dropPlace;
                                if (dest !== "" && dest !== app.path) {
                                    if (dest === app.trashDir) app.trashSel();
                                    else app.transfer(copyDrag ? "copy" : "move", dest, app.selPaths);
                                }
                                drag = false; app.dropPath = ""; app.dropPlace = "";
                            }
                            pressIdx = -1; band = false;
                        }
                        onDoubleClicked: mouse => {
                            const i = indexAt(mouse.x, mouse.y);
                            if (i >= 0 && mouse.button === Qt.LeftButton) app.openItem(app.shown[i]);
                        }
                    }
                    // files dropped from other apps: copy them in
                    DropArea {
                        anchors.fill: parent; z: 4
                        keys: ["text/uri-list"]
                        onDropped: drop => {
                            const ps = drop.urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, "")));
                            if (ps.length && !app.isTrash && !app.isRecents) app.transfer("copy", app.path, ps);
                        }
                    }
                    Item {   // the files being dragged
                        id: dragIcon
                        z: 7; visible: hit.drag
                        x: hit.gx - 24; y: hit.gy - 24; width: 48; height: 48; opacity: 0.85
                        FileIcon { anchors.fill: parent; size: 48; item: app.selItem || (app.shown.find(i => i.path === app.selPaths[0]) || null) }
                        Rectangle {
                            visible: app.selPaths.length > 1
                            anchors { right: parent.right; top: parent.top; rightMargin: -6; topMargin: -6 }
                            width: Math.max(18, cnt.implicitWidth + 8); height: 18; radius: 9; color: app.cBlue
                            Text { id: cnt; anchors.centerIn: parent; text: app.selPaths.length; color: "white"; font.pixelSize: 11; font.weight: Font.DemiBold }
                        }
                        Rectangle {   // "+" badge while copying (Ctrl held)
                            visible: hit.copyDrag
                            anchors { left: parent.left; bottom: parent.bottom; leftMargin: -6; bottomMargin: -6 }
                            width: 18; height: 18; radius: 9; color: "#30d158"
                            Text { anchors.centerIn: parent; text: "+"; color: "white"; font.pixelSize: 14; font.weight: Font.Bold }
                        }
                    }
                    Item {   // system drag to other apps (see hit.maybeExternal)
                        id: extDrag
                        width: 48; height: 48; visible: false
                        Drag.dragType: Drag.Automatic
                        Drag.supportedActions: Qt.CopyAction | Qt.MoveAction
                        Drag.proposedAction: Qt.CopyAction
                        Drag.onDragFinished: dropAction => { hit.extStarted = false; hit.pressIdx = -1; hit.drag = false; app.refreshNow(); }
                        function begin(paths, copy) {
                            const uris = paths.map(p => "file://" + p.split("/").map(encodeURIComponent).join("/"));
                            Drag.proposedAction = copy ? Qt.CopyAction : Qt.MoveAction;
                            Drag.mimeData = { "text/uri-list": uris.join("\r\n") + "\r\n", "text/plain": paths.join("\n") };
                            Drag.active = true;
                        }
                    }
                    Rectangle {   // the rubber band
                        z: 6; visible: hit.band && (Math.abs(hit.cx - hit.bx) > 2 || Math.abs(hit.cy - hit.by) > 2)
                        x: Math.min(hit.bx, hit.cx); y: Math.min(hit.by, hit.cy)
                        width: Math.abs(hit.cx - hit.bx); height: Math.abs(hit.cy - hit.by)
                        color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.06); border.width: 1; border.color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.45) : Qt.rgba(0, 0, 0, 0.30)
                    }

                    // empty folder / no results
                    Text {
                        visible: app.shown.length === 0 && (app.view === "icons" || app.view === "list")
                        anchors.centerIn: parent
                        text: app.isSearch ? "No results" : (app.isTrash ? "The Trash is empty" : "")
                        color: app.cDim; font.family: app.font; font.pixelSize: 15; font.weight: Font.DemiBold
                    }

                    // icons view
                    GridView {
                        id: grid
                        visible: app.view === "icons"
                        anchors { fill: parent; margins: 14 }
                        cellWidth: 112; cellHeight: 108
                        clip: true; boundsBehavior: Flickable.StopAtBounds
                        model: app.view === "icons" ? app.shown : []
                        delegate: Item {
                            id: cell
                            required property var modelData
                            width: grid.cellWidth; height: grid.cellHeight
                            readonly property bool sel: app.sel[modelData.path] === true
                            readonly property bool renaming: app.renameOpen && app.renamePath === modelData.path
                            Rectangle {
                                width: 76; height: 76; radius: 8; x: (parent.width - width) / 2; y: 0
                                color: app.dropPath === cell.modelData.path ? Qt.rgba(0.04, 0.52, 1, 0.45) : cell.sel ? (MacStyle.dark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.09)) : "transparent"
                            }
                            FileIcon { x: (parent.width - 64) / 2; y: 6; size: 64; item: cell.modelData }
                            Rectangle {
                                visible: !cell.renaming
                                anchors.horizontalCenter: parent.horizontalCenter; y: 80
                                id: lblBox
                                width: Math.min(parent.width - 6, lbl.implicitWidth + 10); height: lbl.implicitHeight + 2; radius: 4
                                color: cell.sel ? app.cSelRow : "transparent"
                                Text {
                                    id: lbl
                                    anchors.centerIn: parent; width: parent.parent.width - 14
                                    text: cell.modelData.label; color: cell.sel ? "white" : app.cText
                                    font.family: app.font; font.pixelSize: 12
                                    horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                                    maximumLineCount: cell.sel ? 3 : 2; elide: Text.ElideRight
                                }
                            }
                            TagDots { tags: cell.modelData.tags; x: lblBox.x - width - 1; y: 82; z: 3; visible: !cell.renaming && shown.length > 0 }
                            Loader {   // inline rename
                                active: cell.renaming
                                anchors.horizontalCenter: parent.horizontalCenter; y: 78
                                width: parent.width - 4
                                sourceComponent: RenameField { name: cell.modelData.label; centered: true; onCommit: n => app.commitRename(n); onCancel: { app.renameOpen = false; winRoot.forceActiveFocus(); } }
                            }
                            MouseArea {
                                anchors.fill: parent; enabled: !cell.renaming
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onPressed: mouse => {
                                    if (mouse.button === Qt.RightButton) {
                                        if (!cell.sel) app.select(cell.modelData.path, false);
                                        const p = mapToItem(winRoot, mouse.x, mouse.y);
                                        app.showCtx(app.isTrash ? "trash" : "item", p.x, p.y);
                                    } else app.clickSelect(cell.modelData.path, mouse.modifiers);
                                }
                                onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) app.openItem(cell.modelData); }
                            }
                        }
                    }

                    // list view
                    Item {
                        id: listBox
                        visible: app.view === "list"
                        anchors.fill: parent
                        readonly property int kindW: width > 700 ? 150 : 0
                        readonly property int sizeW: width > 520 ? 90 : 0
                        readonly property int dateW: width > 400 ? (width > 700 ? 190 : 150) : 0
                        Row {
                            id: head
                            x: 0; width: parent.width; height: 26
                            Repeater {
                                model: [{ k: "name", t: "Name" }, { k: "date", t: "Date Modified" }, { k: "size", t: "Size" }, { k: "kind", t: "Kind" }]
                                delegate: Item {
                                    required property var modelData
                                    readonly property var cw: ({ name: head.width - listBox.dateW - listBox.sizeW - listBox.kindW, date: listBox.dateW, size: listBox.sizeW, kind: listBox.kindW })
                                    width: cw[modelData.k]; visible: width > 0; clip: true; height: head.height
                                    Text { x: modelData.k === "name" ? 36 : 6; anchors.verticalCenter: parent.verticalCenter
                                        text: modelData.t; color: app.sortKey === modelData.k ? app.cText : app.cDim
                                        font.family: app.font; font.pixelSize: 12; font.weight: app.sortKey === modelData.k ? Font.DemiBold : Font.Normal }
                                    MacIcon { visible: app.sortKey === modelData.k; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                        symbol: app.sortDesc ? "chevron.down" : "chevron.up"; size: 9; color: app.cDim }
                                    Rectangle { visible: modelData.k !== "name"; x: 0; y: 5; width: 1; height: parent.height - 10; color: app.cSep }
                                    MouseArea { anchors.fill: parent; onClicked: app.setSort(modelData.k) }
                                }
                            }
                        }
                        Rectangle { y: head.height; width: parent.width; height: 1; color: app.cSep }
                        ListView {
                            id: list
                            y: head.height + 1; width: parent.width; height: parent.height - head.height - 1
                            clip: true; boundsBehavior: Flickable.StopAtBounds
                            model: app.view === "list" ? app.shown : []
                            delegate: Item {
                                id: row
                                required property var modelData
                                required property int index
                                width: list.width; height: 26
                                readonly property bool sel: app.sel[modelData.path] === true
                                readonly property bool renaming: app.renameOpen && app.renamePath === modelData.path
                                Rectangle {
                                    anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                                    radius: 6
                                    color: app.dropPath === row.modelData.path ? Qt.rgba(0.04, 0.52, 1, 0.55) : row.sel ? app.cSelRow : (row.index % 2 === 1 ? MacStyle.stripe : "transparent")
                                }
                                FileIcon { x: 14; anchors.verticalCenter: parent.verticalCenter; size: 18; item: row.modelData }
                                Text {
                                    visible: !row.renaming
                                    x: 40; width: parent.width - listBox.dateW - listBox.sizeW - listBox.kindW - 46
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.modelData.label; elide: Text.ElideRight
                                    color: row.sel ? "white" : app.cText; font.family: app.font; font.pixelSize: 13
                                }
                                TagDots { tags: row.modelData.tags; anchors.verticalCenter: parent.verticalCenter
                                          x: parent.width - listBox.dateW - listBox.sizeW - listBox.kindW - 8 - width }
                                Loader {
                                    active: row.renaming
                                    x: 38; width: parent.width - listBox.dateW - listBox.sizeW - listBox.kindW - 44; anchors.verticalCenter: parent.verticalCenter
                                    sourceComponent: RenameField { name: row.modelData.label; onCommit: n => app.commitRename(n); onCancel: { app.renameOpen = false; winRoot.forceActiveFocus(); } }
                                }
                                Text {
                                    visible: listBox.dateW > 0; x: parent.width - listBox.dateW - listBox.sizeW - listBox.kindW + 6; width: listBox.dateW - 6; elide: Text.ElideRight
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: app.dateText(row.modelData.mtime)
                                    color: row.sel ? "white" : app.cDim; font.family: app.font; font.pixelSize: 13
                                }
                                Text {
                                    visible: listBox.sizeW > 0; x: parent.width - listBox.sizeW - listBox.kindW + 6; width: listBox.sizeW - 6
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: app.sizeText(row.modelData.size)
                                    color: row.sel ? "white" : app.cDim; font.family: app.font; font.pixelSize: 13
                                }
                                Text {
                                    visible: listBox.kindW > 0; x: parent.width - listBox.kindW + 6; width: listBox.kindW - 16
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: row.modelData.ktext; elide: Text.ElideRight
                                    color: row.sel ? "white" : app.cDim; font.family: app.font; font.pixelSize: 13
                                }
                                MouseArea {
                                    anchors.fill: parent; enabled: !row.renaming
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onPressed: mouse => {
                                        if (mouse.button === Qt.RightButton) {
                                            if (!row.sel) app.select(row.modelData.path, false);
                                            const p = mapToItem(winRoot, mouse.x, mouse.y);
                                            app.showCtx(app.isTrash ? "trash" : "item", p.x, p.y);
                                        } else app.clickSelect(row.modelData.path, mouse.modifiers);
                                    }
                                    onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) app.openItem(row.modelData); }
                                }
                            }
                        }
                    }

                    // ============================================================ columns view
                    Flickable {
                        id: colFlick
                        visible: app.view === "columns"
                        anchors.fill: parent
                        contentWidth: colRow.width; contentHeight: height
                        clip: true; boundsBehavior: Flickable.StopAtBounds; flickableDirection: Flickable.HorizontalFlick
                        onContentWidthChanged: contentX = Math.max(0, contentWidth - width)
                        Row {
                            id: colRow
                            height: parent.height
                            Repeater {
                                model: app.view === "columns" ? app.folderCrumbs.length : 0
                                delegate: Item {
                                    id: colItem
                                    required property int index
                                    readonly property bool isLast: index === app.folderCrumbs.length - 1
                                    readonly property string dirPath: app.folderCrumbs[index].path
                                    property var listed: []
                                    width: 240; height: colRow.height
                                    Process {
                                        id: colProc
                                        command: ["python3", Quickshell.shellPath("scripts/desktop-items.py"), colItem.dirPath, app.showHidden ? "1" : "0"]
                                        stdout: StdioCollector { onStreamFinished: { try { colItem.listed = JSON.parse(text); } catch (e) {} } }
                                    }
                                    Component.onCompleted: { if (!app.isTrash && !app.isRecents) colProc.running = true; }
                                    Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: app.cSep }
                                    ListView {
                                        anchors { fill: parent; margins: 6; rightMargin: 7 }
                                        clip: true; boundsBehavior: Flickable.StopAtBounds
                                        model: colItem.isLast ? app.shown : colItem.listed
                                        delegate: Item {
                                            id: cRow
                                            required property var modelData
                                            width: ListView.view.width; height: 26
                                            readonly property bool inChain: !colItem.isLast && colItem.index + 1 < app.folderCrumbs.length && app.folderCrumbs[colItem.index + 1].path === modelData.path
                                            readonly property bool sel: colItem.isLast && app.sel[modelData.path] === true
                                            readonly property bool renaming: app.renameOpen && app.renamePath === modelData.path && colItem.isLast
                                            Rectangle {
                                                anchors.fill: parent; radius: 6
                                                color: cRow.sel ? app.cSelRow : (cRow.inChain ? MacStyle.segSel : "transparent")
                                            }
                                            FileIcon { x: 8; anchors.verticalCenter: parent.verticalCenter; size: 18; item: cRow.modelData }
                                            Text {
                                                visible: !cRow.renaming
                                                x: 34; width: parent.width - 34 - 22; anchors.verticalCenter: parent.verticalCenter
                                                text: cRow.modelData.label; elide: Text.ElideRight
                                                color: cRow.sel ? "white" : app.cText; font.family: app.font; font.pixelSize: 13
                                            }
                                            Loader {
                                                active: cRow.renaming
                                                x: 32; width: parent.width - 54; anchors.verticalCenter: parent.verticalCenter
                                                sourceComponent: RenameField { name: cRow.modelData.label; onCommit: n => app.commitRename(n); onCancel: { app.renameOpen = false; winRoot.forceActiveFocus(); } }
                                            }
                                            TagDots { tags: cRow.modelData.tags; anchors { right: parent.right; rightMargin: 22; verticalCenter: parent.verticalCenter } }
                                            MacIcon {
                                                visible: cRow.modelData.kind === "dir"
                                                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                                                symbol: "chevron.right"; size: 8; color: cRow.sel ? "white" : app.cDim
                                            }
                                            MouseArea {
                                                anchors.fill: parent; enabled: !cRow.renaming
                                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                                onPressed: mouse => {
                                                    winRoot.forceActiveFocus();
                                                    if (mouse.button === Qt.RightButton) {
                                                        if (!app.sel[cRow.modelData.path]) { app.sel = ({}); app.select(cRow.modelData.path, false); }
                                                        const p = mapToItem(winRoot, mouse.x, mouse.y);
                                                        app.showCtx(app.isTrash ? "trash" : "item", p.x, p.y);
                                                    } else if (cRow.modelData.kind === "dir") {
                                                        app.go(cRow.modelData.path);
                                                    } else {
                                                        if (!colItem.isLast) app.go(colItem.dirPath);
                                                        app.select(cRow.modelData.path, false);
                                                    }
                                                }
                                                onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton && cRow.modelData.kind !== "dir") app.openItem(cRow.modelData); }
                                            }
                                        }
                                    }
                                }
                            }
                            // preview of the selected file, like Finder's last column
                            Item {
                                width: app.selItem && app.selItem.kind !== "dir" && !app.showPreview ? 280 : 0
                                height: colRow.height; visible: width > 0
                                Column {
                                    visible: app.selItem !== null
                                    anchors { top: parent.top; topMargin: 30; horizontalCenter: parent.horizontalCenter }
                                    width: 240; spacing: 10
                                    FileIcon { anchors.horizontalCenter: parent.horizontalCenter; size: 160; item: app.selItem }
                                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                                        text: app.selItem ? app.selItem.label : ""; color: app.cText; font.family: app.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter
                                        text: app.selItem ? app.selItem.ktext + " - " + app.sizeText(app.selItem.size) : ""; color: app.cDim; font.family: app.font; font.pixelSize: 12 }
                                    Text { width: parent.width; horizontalAlignment: Text.AlignHCenter
                                        text: app.selItem ? "Modified " + app.dateText(app.selItem.mtime) : ""; color: app.cDim; font.family: app.font; font.pixelSize: 12 }
                                }
                            }
                        }
                    }

                    // ============================================================ gallery view
                    Item {
                        id: gallery
                        visible: app.view === "gallery"
                        anchors.fill: parent
                        readonly property var cur: {
                            for (const it of app.shown) if (app.sel[it.path]) return it;
                            return app.shown.length ? app.shown[0] : null;
                        }
                        Item {
                            anchors { left: parent.left; right: parent.right; top: parent.top; bottom: strip.top; margins: 14 }
                            FileIcon {
                                anchors.centerIn: parent
                                size: Math.min(parent.width, parent.height - 10) * (gallery.cur && gallery.cur.kind === "image" ? 1 : 0.6)
                                item: gallery.cur
                            }
                        }
                        Rectangle { id: stripSep; anchors { left: parent.left; right: parent.right; bottom: strip.top } height: 1; color: app.cSep }
                        ListView {
                            id: strip
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: 112; orientation: ListView.Horizontal; clip: true; spacing: 4; leftMargin: 10; rightMargin: 10
                            boundsBehavior: Flickable.StopAtBounds
                            model: app.view === "gallery" ? app.shown : []
                            delegate: Item {
                                id: gCell
                                required property var modelData
                                width: 88; height: strip.height
                                readonly property bool cur: gallery.cur !== null && gallery.cur.path === modelData.path
                                Rectangle { x: 4; y: 8; width: 80; height: 80; radius: 8; color: gCell.cur ? MacStyle.sidebarSel : "transparent" }
                                FileIcon { x: 12; y: 16; size: 64; item: gCell.modelData }
                                MouseArea {
                                    anchors.fill: parent
                                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                                    onPressed: mouse => {
                                        winRoot.forceActiveFocus();
                                        app.select(gCell.modelData.path, false);
                                        if (mouse.button === Qt.RightButton) { const p = mapToItem(winRoot, mouse.x, mouse.y); app.showCtx(app.isTrash ? "trash" : "item", p.x, p.y); }
                                    }
                                    onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) app.openItem(gCell.modelData); }
                                }
                            }
                        }
                    }
                }

                // ---- preview pane (View > Show Preview, always on in Gallery): thumbnail, kind, Information, actions
                Item {
                    id: previewPane
                    visible: app.showPreview || app.view === "gallery"
                    x: parent.width - width; y: bar.height + 1; width: 300
                    height: parent.height - bar.height - 1 - (app.showPathBar ? 28 : 0) - app.pickBarH
                    readonly property var it: app.selItem || (app.view === "gallery" ? gallery.cur : null)
                    property var extra: ({})
                    property bool more: false
                    onItChanged: { extra = ({}); if (it) { pinfo.command = ["python3", app.ops, "info", it.path]; pinfo.running = false; pinfo.running = true; } }
                    Process { id: pinfo; stdout: StdioCollector { onStreamFinished: { try { previewPane.extra = JSON.parse(text); } catch (e) {} } } }
                    Rectangle { width: 1; height: parent.height; color: app.cSep }
                    Column {
                        visible: previewPane.it !== null
                        x: 16; y: 12; width: parent.width - 32; spacing: 8
                        FileIcon { visible: app.view !== "gallery"; anchors.horizontalCenter: parent.horizontalCenter; size: previewPane.it && previewPane.it.kind === "image" ? 250 : 120; item: previewPane.it }
                        Item { visible: app.view !== "gallery"; width: 1; height: 6 }
                        Row {   // Gallery (macOS 27): small icon left, name + kind right
                            visible: app.view === "gallery"; width: parent.width; spacing: 12
                            FileIcon { size: 40; item: previewPane.it }
                            Column {
                                width: parent.width - 52; anchors.verticalCenter: parent.verticalCenter; spacing: 1
                                Text { width: parent.width; elide: Text.ElideRight; text: previewPane.it ? previewPane.it.label : ""; color: app.cText; font.family: app.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                                Text { text: previewPane.it ? previewPane.it.ktext + (previewPane.it.size >= 0 ? " - " + app.sizeText(previewPane.it.size) : "") : ""; color: app.cDim; font.family: app.font; font.pixelSize: 13 }
                            }
                        }
                        Text { visible: app.view !== "gallery"; width: parent.width; wrapMode: Text.Wrap; text: previewPane.it ? previewPane.it.label : ""; color: app.cText; font.family: app.font; font.pixelSize: 17; font.weight: Font.DemiBold }
                        Text { visible: app.view !== "gallery"; text: previewPane.it ? previewPane.it.ktext + (previewPane.it.size >= 0 ? " - " + app.sizeText(previewPane.it.size) : "") : ""; color: app.cDim; font.family: app.font; font.pixelSize: 14 }
                        Item {
                            width: parent.width; height: 28
                            Text { anchors { left: parent.left; bottom: parent.bottom } text: "Information"; color: app.cText; font.family: app.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                            Text {
                                anchors { right: parent.right; bottom: parent.bottom }
                                text: previewPane.more ? "Show Less" : "Show More"; color: app.cBlue; font.family: app.font; font.pixelSize: 12
                                MouseArea { anchors.fill: parent; anchors.margins: -4; cursorShape: Qt.PointingHandCursor; onClicked: previewPane.more = !previewPane.more }
                            }
                        }
                        Repeater {
                            model: previewPane.it ? (previewPane.extra.born ? [{ k: "Created", v: app.dateText(previewPane.extra.born) }] : []).concat([{ k: "Modified", v: app.dateText(previewPane.it.mtime) }]).concat(previewPane.extra.dim ? [{ k: "Dimensions", v: previewPane.extra.dim }] : []).concat(previewPane.it.orig ? [{ k: "Where", v: previewPane.it.orig }] : []).concat(previewPane.more ? [{ k: "Kind", v: previewPane.it.ktext }, { k: "Size", v: previewPane.it.size >= 0 ? app.sizeText(previewPane.it.size) : "—" }, { k: "Location", v: previewPane.it.path.replace(/\/[^\/]*$/, "") || "/" }] : []) : []
                            delegate: Row {
                                required property var modelData
                                width: previewPane.width - 32; spacing: 10
                                Text { width: 70; text: modelData.k; color: app.cDim; font.family: app.font; font.pixelSize: 12 }
                                Text { width: parent.width - 80; text: modelData.v; wrapMode: Text.Wrap; color: app.cText; font.family: app.font; font.pixelSize: 12 }
                            }
                        }
                    }
                    Rectangle { y: parent.height - 64; width: parent.width; height: 1; color: app.cSep; visible: previewPane.it !== null }
                    Row {   // Rotate Left / Markup / More…
                        visible: previewPane.it !== null
                        y: parent.height - 58; width: parent.width
                        Repeater {
                            model: [{ t: "Rotate Left", ic: "rotate.left", act: 0 }, { t: "Markup", ic: "pencil.tip.crop.circle", act: 1 }, { t: "More…", ic: "ellipsis.circle", act: 2 }]
                            delegate: Item {
                                required property var modelData
                                width: previewPane.width / 3; height: 54
                                opacity: modelData.act === 0 && !app.oneImage ? 0.35 : 1
                                MacIcon { anchors.horizontalCenter: parent.horizontalCenter; y: 8; symbol: modelData.ic; size: 20; color: app.cDim }
                                Text { anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 34 } text: modelData.t; color: app.cDim; font.family: app.font; font.pixelSize: 11 }
                                MouseArea {
                                    anchors.fill: parent
                                    onClicked: mouse => {
                                        if (modelData.act === 0) app.rotateSel("left");
                                        else if (modelData.act === 1) { if (previewPane.it) Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-preview"), previewPane.it.path]); }
                                        else { const p = mapToItem(winRoot, mouse.x, mouse.y); app.showCtx(app.isTrash ? "trash" : (app.selPaths.length ? "item" : "empty"), p.x - 160, p.y - 300); }
                                    }
                                }
                            }
                        }
                    }
                }

                // ---- path bar
                Rectangle {
                    visible: app.showPathBar
                    y: parent.height - 28; width: parent.width - (previewPane.visible ? previewPane.width : 0); height: 28
                    color: app.cToolbar
                    Item {
                      x: 12; width: parent.width - 150; height: parent.height; clip: true
                    Row {
                        id: crumbRow
                        x: Math.min(0, parent.width - width); anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        Repeater {
                            model: app.crumbs
                            delegate: Row {
                                id: crumb
                                required property var modelData
                                required property int index
                                spacing: 4
                                readonly property bool isFile: index === app.crumbs.length - 1 && app.selItem !== null && app.selItem.kind !== "dir" && app.barPath === app.selPaths[0]
                                MacIcon {
                                    visible: crumb.modelData.disk === true || crumb.modelData.trash === true
                                    anchors.verticalCenter: parent.verticalCenter; size: 14
                                    symbol: crumb.modelData.trash ? "trash" : "internaldrive"; color: app.cDim
                                }
                                FileIcon {
                                    visible: crumb.modelData.disk !== true && crumb.modelData.trash !== true
                                    anchors.verticalCenter: parent.verticalCenter; size: 14
                                    item: crumb.isFile ? app.selItem : ({ kind: "dir", name: "", hidden: false })
                                }
                                Text {
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: crumb.modelData.name
                                    color: crumb.index === app.crumbs.length - 1 ? app.cText : app.cDim
                                    font.family: app.font; font.pixelSize: 12
                                    MouseArea { anchors.fill: parent; onClicked: app.go(crumb.modelData.path) }
                                }
                                MacIcon {
                                    visible: crumb.index < app.crumbs.length - 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    symbol: "chevron.right"; size: 8; color: app.cDim
                                }
                            }
                        }
                    }
                    }
                    Text {
                        anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                        text: app.selPaths.length > 0 ? app.selPaths.length + " of " + app.shown.length + " selected" : app.shown.length + (app.shown.length === 1 ? " item" : " items")
                        color: app.cDim; font.family: app.font; font.pixelSize: 12
                    }
                }

                // ---- picker bar (portal FileChooser): Cancel / Open at the bottom, like a macOS open panel
                Rectangle {
                    visible: app.picking
                    z: 200; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: app.pickBarH
                    color: app.cToolbar
                    Rectangle { width: parent.width; height: 1; color: MacStyle.panelEdge }
                    Text { visible: !app.pickSave; x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 220; elide: Text.ElideMiddle
                        text: app.pickDirs ? "Choose a folder" : app.selPaths.length > 1 ? app.selPaths.length + " items selected" : app.pickGlobs.length ? "Only " + app.pickGlobs.join(", ") + " files can be chosen" : ""
                        color: app.cText; opacity: 0.6; font.family: app.font; font.pixelSize: 12 }
                    Rectangle {
                        visible: app.pickSave; x: 16; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 230; height: 28; radius: 8; color: MacStyle.field
                        TextInput { anchors { fill: parent; leftMargin: 10; rightMargin: 10 } verticalAlignment: TextInput.AlignVCenter; clip: true
                            text: app.pickName; onTextEdited: app.pickName = text; color: app.cText; font.family: app.font; font.pixelSize: 13
                            Keys.onReturnPressed: app.pickConfirm(); Keys.onEscapePressed: app.cancelPick() }
                    }
                    Row {
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 10
                        Rectangle { width: 82; height: 28; radius: 14; color: MacStyle.field
                            Text { anchors.centerIn: parent; text: "Cancel"; color: app.cText; font.family: app.font; font.pixelSize: 13 }
                            MouseArea { anchors.fill: parent; onClicked: app.cancelPick() } }
                        Rectangle { width: 92; height: 28; radius: 14; color: app.cBlue
                            Text { anchors.centerIn: parent; text: app.pickLabel; color: "white"; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                            MouseArea { anchors.fill: parent; onClicked: app.pickConfirm() } }
                    }
                }

                // ---- operation progress (copy / move / ...): skeleton-style bar when the size is unknown, never a spinner
                Rectangle {
                    id: progBox
                    visible: app.opBusy
                    z: 150; anchors { right: parent.right; bottom: parent.bottom; rightMargin: 16; bottomMargin: (app.showPathBar ? 28 : 0) + app.pickBarH + 14 }
                    width: 280; height: 62; radius: 14
                    color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
                    Text { x: 14; y: 10; width: parent.width - 70; elide: Text.ElideRight; text: app.opLabel; color: app.cText; font.family: app.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    MacIconButton { anchors { right: parent.right; rightMargin: 8; top: parent.top; topMargin: 6 } width: 24; height: 24; symbol: "xmark"; iconSize: 10; onClicked: app.stopOp() }
                    Rectangle {
                        x: 14; y: 36; width: parent.width - 28; height: 6; radius: 3; color: MacStyle.field; clip: true
                        Rectangle {
                            id: pfill
                            height: parent.height; radius: 3; color: app.cBlue
                            width: app.opTotal > 0 ? parent.width * Math.min(1, app.opDone / app.opTotal) : parent.width * 0.35
                            Behavior on width { NumberAnimation { duration: 120 } }
                            SequentialAnimation on opacity { running: app.opTotal <= 0 && app.opBusy; loops: Animation.Infinite
                                NumberAnimation { to: 0.35; duration: 600 } NumberAnimation { to: 1; duration: 600 } }
                        }
                    }
                }
            }

            // ============================================================ context menus
            MouseArea {   // a click anywhere else closes the menu
                anchors.fill: parent; z: 90; visible: app.ctxMode !== ""
                acceptedButtons: Qt.AllButtons
                onPressed: app.ctxMode = ""
            }
            MacMenuPanel {   // item menu
                id: itemMenu
                visible: app.ctxMode === "item"
                width: 244
                x: Math.max(6, Math.min(winRoot.width - width - 6, app.ctxX))
                y: Math.max(6, Math.min(winRoot.height - height - 6, app.ctxY))
                MacMenuItem { text: "New Folder with Selection (" + app.selPaths.length + (app.selPaths.length === 1 ? " Item)" : " Items)"); symbol: "folder.badge.plus"; onTriggered: app.newFolderWithSelection() }
                MacMenuItem { text: "Open"; symbol: "arrow.up.forward.app"; onTriggered: app.openSel() }
                MacMenuItem { text: "Open in Preview"; symbol: "eye"; visible: app.selPaths.length > 0 && app.selPaths.every(p => /\.(pdf|jpe?g|png|webp|bmp|gif|tiff?|svg)$/i.test(p)); height: visible ? 24 : 0
                    onTriggered: app.openWith("ishell:preview") }
                MacMenuItem { text: "Open in TextEdit"; symbol: "document"; visible: app.selPaths.length > 0 && app.selPaths.every(p => app.textExt.test(p)); height: visible ? 24 : 0
                    onTriggered: app.openWith("ishell:textedit") }
                Item {   // Open With ▸
                    width: parent.width; height: 24
                    MacMenuItem { id: owRow; text: "Open With"; anchors.fill: parent; enabled: app.selPaths.length === 1 }
                    MacIcon { anchors { right: parent.right; rightMargin: 11; verticalCenter: parent.verticalCenter } symbol: "chevron.right"; size: 9; color: owRow.enabled ? MacStyle.text : MacStyle.iconDim }
                    MouseArea { anchors.fill: parent; hoverEnabled: true; enabled: owRow.enabled; onEntered: app.openWithShown = true; onClicked: app.openWithShown = true }
                }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Move to Trash"; symbol: "trash"; onTriggered: app.trashSel() }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Get Info"; symbol: "info.circle"; onTriggered: app.startInfo() }
                MacMenuItem { text: "Rename"; symbol: "pencil"; onTriggered: app.startRename() }
                MacMenuItem { text: "Uncompress"; symbol: "folder"; visible: app.selPaths.length > 0 && app.selPaths.every(p => app.archiveExt.test(p)); height: visible ? 24 : 0; onTriggered: app.extractSel() }
                MacMenuItem { text: app.selPaths.length === 1 ? "Compress \"" + app.baseName(app.selPaths[0]) + "\"" : "Compress " + app.selPaths.length + " Items"; symbol: "folder"; onTriggered: app.compress() }
                MacMenuItem { text: "Duplicate"; symbol: "plus.square.on.square"; onTriggered: app.duplicateSel() }
                MacMenuItem { text: "Make Alias"; symbol: "arrowshape.turn.up.right.fill"; onTriggered: app.aliasSel() }
                MacMenuItem { text: "Quick Look"; symbol: "eye"; onTriggered: app.quickLook() }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Copy"; onTriggered: app.copySel(false) }
                MacMenuItem { text: app.selPaths.length === 1 ? "Copy \"" + app.baseName(app.selPaths[0]) + "\" as Pathname" : "Copy as Pathnames"; onTriggered: app.copyPathSel() }
                MacMenuItem { text: "Cut"; onTriggered: app.copySel(true) }
                MacMenuItem { text: "Share…"; symbol: "square.and.arrow.up"; enabled: false }
                MacMenuItem { separator: true }
                Item {   // the tag colours: a click toggles that tag on the selection (a ring marks the ones every selected item has)
                    width: parent.width; height: 28
                    Row {
                        x: 10; anchors.verticalCenter: parent.verticalCenter; spacing: 7
                        Repeater {
                            model: MacStyle.tagColors
                            delegate: Rectangle {
                                required property var modelData
                                width: 16; height: 16; radius: 8; color: modelData[1]
                                border.width: app.selHasTag(modelData[0]) ? 2 : 0; border.color: MacStyle.dark ? "#ffffff" : "#1d1d1f"
                                scale: tma.containsMouse ? 1.15 : 1
                                Behavior on scale { NumberAnimation { duration: 90 } }
                                MouseArea { id: tma; anchors.fill: parent; hoverEnabled: true; onClicked: { app.toggleTag(modelData[0]); app.ctxMode = ""; } }
                            }
                        }
                    }
                }
                MacMenuItem { text: "Tags…"; symbol: "tag"; onTriggered: app.showCtx("tags", app.ctxX, app.ctxY) }
                MacMenuItem { text: "Remove All Tags"; symbol: "tag"; visible: app.selAnyTag; height: visible ? 24 : 0; onTriggered: { app.clearTags(); app.ctxMode = ""; } }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Set Desktop Picture"; symbol: "photo.on.rectangle"; enabled: app.oneImage
                    onTriggered: { Settings.set("wallpaper.source", app.selPaths[0]); app.ctxMode = ""; } }
            }
            MacMenuPanel {   // Open With submenu
                visible: app.ctxMode === "item" && app.openWithShown
                width: 220
                x: itemMenu.x + itemMenu.width - 6 + width > winRoot.width ? itemMenu.x - width + 6 : itemMenu.x + itemMenu.width - 6
                y: itemMenu.y + 60
                MacMenuItem { text: "Preview"; visible: /\.(pdf|jpe?g|png|webp|bmp|gif|tiff?|svg)$/i.test(app.selPaths[0] || ""); height: visible ? 24 : 0; onTriggered: app.openWith("ishell:preview") }
                MacMenuItem { text: "TextEdit"; visible: app.selPaths.length === 1 && !(app.selItem && app.selItem.kind === "dir"); height: visible ? 24 : 0; onTriggered: app.openWith("ishell:textedit") }
                MacMenuItem { text: "Photos"; visible: app.oneImage; height: visible ? 24 : 0; onTriggered: app.openWith("ishell:photos") }
                Repeater { model: app.openWithApps; delegate: MacMenuItem { required property var modelData; text: modelData.name; onTriggered: app.openWith(modelData.id) } }
            }
            MacMenuPanel {   // right click on a tag in the sidebar
                visible: app.ctxMode === "tagrow"
                width: 190
                x: Math.max(6, Math.min(winRoot.width - width - 6, app.ctxX))
                y: Math.max(6, Math.min(winRoot.height - height - 6, app.ctxY))
                MacMenuItem { text: "Rename “" + app.tagLabel(app.ctxTag) + "”…"; symbol: "pencil"; onTriggered: { app.ctxMode = ""; app.renamingTag = app.ctxTag; } }
                MacMenuItem { text: "Reset Name"; enabled: app.tagLabel(app.ctxTag) !== app.ctxTag; onTriggered: { app.ctxMode = ""; app.setTagName(app.ctxTag, ""); } }
            }
            MacMenuPanel {   // Tags: toggle a colour on the selection (also opened from the toolbar's tag button)
                id: tagsMenu
                visible: app.ctxMode === "tags"
                width: 200
                x: Math.max(6, Math.min(winRoot.width - width - 6, app.ctxX))
                y: Math.max(6, Math.min(winRoot.height - height - 6, app.ctxY))
                Repeater {
                    model: MacStyle.tagColors
                    delegate: Item {
                        required property var modelData
                        width: tagsMenu.width; height: 26
                        Rectangle { anchors.fill: parent; anchors.leftMargin: 4; anchors.rightMargin: 4; radius: 6; color: tra.containsMouse ? MacStyle.accent : "transparent" }
                        Rectangle { x: 14; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: modelData[1] }
                        Text { x: 36; anchors.verticalCenter: parent.verticalCenter; text: app.tagLabel(modelData[0]); color: tra.containsMouse ? "white" : MacStyle.text; font.family: app.font; font.pixelSize: 13 }
                        MacIcon { visible: app.selHasTag(modelData[0]); anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                  symbol: "checkmark"; size: 11; color: tra.containsMouse ? "white" : MacStyle.text }
                        MouseArea { id: tra; anchors.fill: parent; hoverEnabled: true; onClicked: { app.toggleTag(modelData[0]); app.ctxMode = ""; } }
                    }
                }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Remove All Tags"; enabled: app.selAnyTag; onTriggered: { app.clearTags(); app.ctxMode = ""; } }
            }
            MacMenuPanel {   // menu of empty space
                id: emptyMenu
                visible: app.ctxMode === "empty"
                width: 244
                x: Math.max(6, Math.min(winRoot.width - width - 6, app.ctxX))
                y: Math.max(6, Math.min(winRoot.height - height - 6, app.ctxY))
                MacMenuItem { text: "New Folder"; symbol: "folder.badge.plus"; enabled: !app.isRecents; onTriggered: app.newFolder() }
                MacMenuItem { text: "New Terminal at Folder"; symbol: "desktopcomputer"; enabled: !app.isRecents && !app.isTrash; onTriggered: app.terminalHere() }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Paste Item"; enabled: !app.isRecents && (app.clip.paths.length > 0 || true); onTriggered: app.paste() }
                MacMenuItem { text: "Get Info"; symbol: "info.circle"; enabled: false }
                MacMenuItem { separator: true }
                MacMenuItem { text: "as Icons"; checked: app.view === "icons"; onTriggered: { app.view = "icons"; app.ctxMode = ""; } }
                MacMenuItem { text: "as List"; checked: app.view === "list"; onTriggered: { app.view = "list"; app.ctxMode = ""; } }
                MacMenuItem { text: "as Columns"; checked: app.view === "columns"; onTriggered: { app.view = "columns"; app.ctxMode = ""; } }
                MacMenuItem { text: "as Gallery"; checked: app.view === "gallery"; onTriggered: { app.view = "gallery"; app.ctxMode = ""; } }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Show Preview"; checked: app.showPreview; onTriggered: { app.showPreview = !app.showPreview; app.ctxMode = ""; } }
                MacMenuItem { text: "Show Hidden Files"; checked: app.showHidden; trailing: "Ctrl+H"; onTriggered: { app.toggleHidden(); app.ctxMode = ""; } }
            }
            MacMenuPanel {   // sort pull-down
                visible: app.ctxMode === "sort"
                width: 200
                x: Math.max(6, Math.min(winRoot.width - width - 6, app.ctxX))
                y: app.ctxY
                MacMenuItem { text: "Name"; checked: app.sortKey === "name"; onTriggered: { app.setSort("name"); app.ctxMode = ""; } }
                MacMenuItem { text: "Kind"; checked: app.sortKey === "kind"; onTriggered: { app.setSort("kind"); app.ctxMode = ""; } }
                MacMenuItem { text: "Date Modified"; checked: app.sortKey === "date"; onTriggered: { app.setSort("date"); app.ctxMode = ""; } }
                MacMenuItem { text: "Size"; checked: app.sortKey === "size"; onTriggered: { app.setSort("size"); app.ctxMode = ""; } }
            }
            MacMenuPanel {   // Trash menu
                visible: app.ctxMode === "trash"
                width: 244
                x: Math.max(6, Math.min(winRoot.width - width - 6, app.ctxX))
                y: Math.max(6, Math.min(winRoot.height - height - 6, app.ctxY))
                MacMenuItem { text: "Put Back"; enabled: app.isTrash && app.selPaths.length > 0; onTriggered: app.putBack() }
                MacMenuItem { text: "Delete Immediately…"; enabled: app.isTrash && app.selPaths.length > 0; onTriggered: app.deleteNow() }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Empty Trash…"; onTriggered: app.emptyTrash() }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Get Info"; symbol: "info.circle"; enabled: app.selPaths.length > 0; onTriggered: app.startInfo() }
                MacMenuItem { text: "Quick Look"; symbol: "eye"; enabled: app.selPaths.length > 0; onTriggered: app.quickLook() }
            }

            Rectangle {   // Go to Folder…
                z: 120; visible: app.goOpen
                anchors.horizontalCenter: parent.horizontalCenter; y: 70
                width: 460; height: 96; radius: 14
                color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
                onVisibleChanged: if (visible) { goIn.text = ""; goIn.forceActiveFocus(); }
                MouseArea { anchors.fill: parent }
                Text { x: 18; y: 14; text: "Go to the folder:"; color: app.cText; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                Rectangle {
                    x: 18; y: 40; width: parent.width - 36; height: 36; radius: 8
                    color: MacStyle.field; border.width: 1; border.color: MacStyle.capsuleEdge
                    TextInput {
                        id: goIn
                        anchors { fill: parent; leftMargin: 10; rightMargin: 10 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: app.cText; font.family: app.font; font.pixelSize: 14; clip: true
                        selectionColor: app.cBlue
                        Keys.onEscapePressed: { app.goOpen = false; winRoot.forceActiveFocus(); }
                        onAccepted: {
                            let p = text.trim();
                            if (p.indexOf("~") === 0) p = app.home + p.substring(1);
                            if (p !== "") app.go(p);
                            app.goOpen = false; winRoot.forceActiveFocus();
                        }
                    }
                }
            }

            Rectangle {   // Get Info
                id: infoTagsHost
                z: 120; visible: app.infoOpen
                anchors.centerIn: parent
                width: 360; height: infoCol.height + 36; radius: 20
                color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
                MouseArea { anchors.fill: parent }
                readonly property var tagsOf: (it.tags || [])
                readonly property var it: app.items.find(i => i.path === app.infoPath) || app.searchItems.find(i => i.path === app.infoPath) || ({ label: app.baseName(app.infoPath), name: app.baseName(app.infoPath), kind: "file", ktext: "Document", size: -1, mtime: 0, icon: "", path: app.infoPath })
                Column {
                    id: infoCol
                    x: 18; y: 18; width: parent.width - 36; spacing: 12
                    Row {
                        spacing: 14
                        FileIcon { size: 56; item: parent.parent.parent.it }
                        Column {
                            anchors.verticalCenter: parent.verticalCenter; spacing: 2
                            Text { text: parent.parent.parent.parent.it.label; width: 250; elide: Text.ElideMiddle; color: app.cText; font.family: app.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                            Text { text: parent.parent.parent.parent.it.ktext + (app.infoData.bytes >= 0 ? " - " + app.sizeText(app.infoData.bytes) : ""); color: app.cDim; font.family: app.font; font.pixelSize: 12 }
                        }
                    }
                    Rectangle { width: parent.width; height: 1; color: app.cSep }
                    Repeater {
                        model: [
                            { k: "Kind", v: parent.parent.it.ktext },
                            { k: "Size", v: app.infoData.bytes !== undefined && app.infoData.bytes >= 0 ? app.sizeText(app.infoData.bytes) + " (" + app.infoData.bytes + " bytes)" : "--" },
                            { k: "Where", v: app.infoPath.substring(0, app.infoPath.lastIndexOf("/")) || "/" },
                            { k: "Modified", v: app.dateText(parent.parent.it.mtime) },
                            { k: "Accessed", v: app.infoData.atime ? app.dateText(app.infoData.atime) : "--" },
                            { k: "Dimensions", v: app.infoData.dim || "" },
                            { k: "Permissions", v: (app.infoData.perms || "--") + "   " + (app.infoData.owner || "") + ":" + (app.infoData.group || "") }
                        ].filter(r => r.v !== "")
                        delegate: Row {
                            required property var modelData
                            spacing: 10
                            Text { width: 84; horizontalAlignment: Text.AlignRight; text: modelData.k + ":"; color: app.cDim; font.family: app.font; font.pixelSize: 12 }
                            Text { width: 230; text: modelData.v; wrapMode: Text.WrapAnywhere; color: app.cText; font.family: app.font; font.pixelSize: 12 }
                        }
                    }
                    Row {   // the tags, with the names given to them
                        visible: (parent.parent.it.tags || []).length > 0
                        spacing: 10
                        Text { width: 84; horizontalAlignment: Text.AlignRight; text: "Tags:"; color: app.cDim; font.family: app.font; font.pixelSize: 12 }
                        Flow {
                            width: 230; spacing: 6
                            Repeater {
                                model: infoTagsHost.tagsOf
                                delegate: Row {
                                    required property string modelData
                                    spacing: 5
                                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 10; height: 10; radius: 5; color: MacStyle.tagColor(modelData) }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: app.tagLabel(modelData); color: app.cText; font.family: app.font; font.pixelSize: 12 }
                                }
                            }
                        }
                    }
                    Item {
                        width: parent.width; height: 30
                        MacPush { anchors.right: parent.right; text: "Done"; primary: true; width: 70; onClicked: app.infoOpen = false }
                    }
                }
            }

            Rectangle {   // Quick Look
                z: 125; visible: app.quickOpen
                anchors.fill: parent; color: MacStyle.scrim
                MouseArea { anchors.fill: parent; onClicked: app.quickOpen = false }
                readonly property var it: app.selItem
                Rectangle {
                    anchors.centerIn: parent
                    width: Math.min(parent.width - 80, 760); height: Math.min(parent.height - 80, 520); radius: 20
                    color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
                    MouseArea { anchors.fill: parent }
                    Text {
                        anchors { top: parent.top; topMargin: 12; horizontalCenter: parent.horizontalCenter }
                        text: parent.parent.it ? parent.parent.it.label : ""; color: app.cText
                        font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                    }
                    FileIcon {
                        anchors { centerIn: parent }
                        size: parent.parent.it && parent.parent.it.kind === "image" ? Math.min(parent.width - 48, parent.height - 88) : 160
                        item: parent.parent.it
                    }
                    Text {
                        anchors { bottom: parent.bottom; bottomMargin: 14; horizontalCenter: parent.horizontalCenter }
                        text: parent.parent.it ? parent.parent.it.ktext + " - " + app.sizeText(parent.parent.it.size) + " - " + app.dateText(parent.parent.it.mtime) : ""
                        color: app.cDim; font.family: app.font; font.pixelSize: 12
                    }
                }
            }

            // ============================================================ alerts: errors, confirmations, name conflicts
            MacDialog {
                open: app.dialog.kind === "alert"
                icon: "info.circle"
                title: app.dialog.title || ""
                message: app.dialog.message || ""
                MacPush { text: "OK"; primary: true; onClicked: app.dialog = ({ kind: "" }) }
            }
            MacDialog {
                open: app.dialog.kind === "confirm"
                title: app.dialog.title || ""
                message: app.dialog.message || ""
                MacPush { text: app.dialog.ok || "OK"; primary: true; destructive: app.dialog.destructive === true
                    onClicked: { const r = app.dialog.run; app.dialog = ({ kind: "" }); if (r) r(); } }
                MacPush { text: "Cancel"; onClicked: app.dialog = ({ kind: "" }) }
            }
            MacDialog {
                open: app.dialog.kind === "conflict"
                title: "“" + (app.dialog.name || "") + "” already exists in this location. Do you want to replace it with the one you’re " + (app.dialog.op === "move" ? "moving" : "copying") + "?"
                message: app.dialog.count > 1 ? "This choice applies to all " + app.dialog.count + " items that already exist." : "A newer or older item with the same name already exists."
                MacPush { text: "Keep Both"; primary: true; onClicked: app.startTransfer("keepboth") }
                MacPush { text: "Replace"; onClicked: app.startTransfer("replace") }
                MacPush { text: "Stop"; onClicked: { app.xferPending = null; app.dialog = ({ kind: "" }); } }
            }
        }
    }
}
