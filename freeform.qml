//@ pragma UseQApplication
//@ pragma AppId com.ishell.freeform
import Quickshell
import Quickshell.Io
import QtQuick
import "apps/mac"
import "apps/freeform"

// iShell Freeform: the infinite whiteboard. Boards are saved as ~/<Documents>/Freeform/*.json.
// Look from the references in ref/freeform (macOS Freeform, light): flat sidebar (Boards / Folders), glass capsule toolbar over a
// dotted board, zoom capsule bottom-left, drawing capsule bottom-centre, pen menu, colour popover.
//   qs -p ~/Claude/iShell/freeform.qml        ishell-freeform [FILE...]   (images are added to the open board, .json boards are imported)
ShellRoot {
    id: app

    readonly property string dir: Quickshell.env("ISHELL_FREEFORM_DIR") || (MacDirs.documents + "/Freeform")   // ISHELL_FREEFORM_DIR: harness only
    readonly property string font: MacStyle.font
    readonly property string store: Quickshell.shellPath("scripts/freeform-store.py")
    property var boards: []                  // metadata of every board on disk
    property var folders: []
    property string nav: "all"               // all | recents | shared | favorites | deleted | f:<folder>
    property string viewMode: "list"         // list | gallery
    property string query: ""
    property var cur: null                   // open board meta, null = boards list
    property string popup: ""                // "", pen, shapes, arrange, media, color, format, share, ctx
    property var ctxBoard: null
    property real ctxX: 0
    property real ctxY: 0
    property string errorText: ""
    property bool sidebarOn: true
    property bool drawing: false
    property string renaming: ""             // board id being renamed in the list
    property bool titleEdit: false
    property string confirmPurge: ""
    property bool openPanel: false
    property string notice: ""
    readonly property int sbw: sidebarOn ? 200 : 0
    readonly property bool inBoard: cur !== null

    readonly property var navItems: [
        { id: "all", label: "All Boards", sym: "rectangle.on.rectangle", col: "#4cabcf" },
        { id: "recents", label: "Recents", sym: "clock.fill", col: "#f7a030" },
        { id: "shared", label: "Shared", sym: "person.2.fill", col: "#3478f6" },
        { id: "favorites", label: "Favorites", sym: "heart.fill", col: "#f23f3f" },
        { id: "deleted", label: "Recently Deleted", sym: "trash.fill", col: "#8a8a8c" }
    ]
    function shown() {
        const q = query.trim().toLowerCase();
        let l = boards.filter(b => nav === "deleted" ? b.deleted : !b.deleted);
        if (nav === "favorites") l = l.filter(b => b.fav);
        else if (nav === "shared") l = [];
        else if (nav.startsWith("f:")) l = l.filter(b => b.folder === nav.substring(2));
        else if (nav === "recents") l = l.slice(0, 20);
        if (q !== "") l = l.filter(b => b.name.toLowerCase().indexOf(q) >= 0);
        return l;
    }
    function navLabel() {
        if (nav.startsWith("f:")) return nav.substring(2);
        for (const n of navItems) if (n.id === nav) return n.label;
        return "";
    }
    function countOf(id) {
        if (id === "all") return boards.filter(b => !b.deleted).length;
        if (id === "recents") return Math.min(20, boards.filter(b => !b.deleted).length);
        if (id === "shared") return 0;
        if (id === "favorites") return boards.filter(b => b.fav && !b.deleted).length;
        if (id === "deleted") return boards.filter(b => b.deleted).length;
        return boards.filter(b => !b.deleted && b.folder === id.substring(2)).length;
    }
    function dateText(ms) {
        const d = new Date(ms), n = new Date();
        const hm = d.toLocaleTimeString(Qt.locale("en_US"), "h:mm AP");
        if (d.toDateString() === n.toDateString()) return "Today, " + hm;
        const y = new Date(n.getTime() - 86400000);
        if (d.toDateString() === y.toDateString()) return "Yesterday, " + hm;
        return d.toLocaleDateString(Qt.locale("en_US"), "M/d/yy") + ", " + hm;
    }

    // ================================================================ disk
    Process { id: mk; command: ["mkdir", "-p", app.dir] }
    Process {
        id: lister
        stdout: StdioCollector { onStreamFinished: { try { app.boards = JSON.parse(text); } catch (e) { app.boards = []; } } }
    }
    function refresh() { lister.command = ["python3", store, "list", dir]; lister.running = false; lister.running = true; }
    FileView { id: rd; blockLoading: true; printErrors: false }
    FileView { id: wr; blockWrites: true; atomicWrites: true; printErrors: false }
    FileView { id: foldersFile; path: app.dir + "/.folders.json"; blockLoading: true; blockWrites: true; atomicWrites: true; printErrors: false }
    function loadFolders() { try { const l = JSON.parse(foldersFile.text()); folders = Array.isArray(l) ? l : []; } catch (e) { folders = []; } }
    function saveFolders() { foldersFile.setText(JSON.stringify(folders)); }
    function readBoard(path) { rd.path = path; try { return JSON.parse(rd.text()); } catch (e) { return null; } }
    function writeBoard(meta, items, view) {
        const o = { id: meta.id, name: meta.name, folder: meta.folder || "", created: meta.created, modified: Date.now(), fav: !!meta.fav, deleted: !!meta.deleted, view: view || meta.view || null, items: items };
        wr.path = meta.path; wr.setText(JSON.stringify(o));
    }
    function saveNow() {
        if (!cur) return;
        saveTimer.stop();
        writeBoard(cur, board.serialize(), board.viewState());
    }
    Timer { id: saveTimer; interval: 700; onTriggered: { app.saveNow(); app.refresh(); } }
    function patchBoard(b, patch) {      // change metadata of a board on disk (rename, favourite, folder, delete)
        const j = readBoard(b.path); if (!j) return;
        Object.assign(j, patch, { modified: patch.keepTime ? j.modified : Date.now() }); delete j.keepTime;
        wr.path = b.path; wr.setText(JSON.stringify(j)); refresh();
    }
    function uniqueName(base) {
        const names = boards.map(b => b.name);
        if (names.indexOf(base) < 0) return base;
        for (let i = 2; i < 999; i++) if (names.indexOf(base + " " + i) < 0) return base + " " + i;
        return base;
    }
    function newBoard(open) {
        const id = "b" + Date.now().toString(36), folder = nav.startsWith("f:") ? nav.substring(2) : "";
        const meta = { id: id, path: dir + "/" + id + ".json", name: uniqueName("Untitled"), folder: folder, created: Date.now(), fav: nav === "favorites", deleted: false };
        writeBoard(meta, [], null);
        boards = [Object.assign({ modified: Date.now(), n: 0, thumb: [] }, meta)].concat(boards);
        refresh();
        if (open !== false) openBoard(meta);
        return meta;
    }
    function openBoard(b) {
        const j = readBoard(b.path);
        if (!j) { errorText = "The board “" + b.name + "” could not be opened. The file may be damaged."; return; }
        cur = { id: j.id || b.id, path: b.path, name: j.name || b.name, folder: j.folder || "", created: j.created || Date.now(), fav: !!j.fav, deleted: false };
        board.loadItems(j.items || []);
        board.setView(j.view); board.tool = "select"; drawing = false; popup = "";
        if (!j.view) board.reset();
        Qt.callLater(() => { if (!j.view) board.fit(); });
    }
    function closeBoard() { if (!cur) return; board.endEdit(); saveNow(); cur = null; popup = ""; drawing = false; refresh(); }
    function rename(b, name) {
        const n = name.trim(); if (n === "") return;
        if (cur && cur.id === b.id) { cur = Object.assign({}, cur, { name: n }); saveNow(); refresh(); } else patchBoard(b, { name: n });
    }
    function trashBoard(b) { patchBoard(b, { deleted: true }); }
    function recoverBoard(b) { patchBoard(b, { deleted: false }); }
    function duplicateBoard(b) {
        const j = readBoard(b.path); if (!j) return;
        const id = "b" + Date.now().toString(36);
        j.id = id; j.name = uniqueName(b.name + " copy"); j.created = Date.now(); j.modified = Date.now(); j.deleted = false;
        wr.path = dir + "/" + id + ".json"; wr.setText(JSON.stringify(j)); refresh();
    }
    Process { id: purge; stdout: StdioCollector { onStreamFinished: app.refresh() } }
    function purgeBoards(list) { purge.command = ["python3", store, "purge"].concat(list.map(b => b.path)); purge.running = false; purge.running = true; }
    function addFolder(name) {
        const n = name.trim(); if (n === "" || folders.indexOf(n) >= 0) return;
        folders = folders.concat([n]); saveFolders();
    }

    // ================================================================ files dropped / opened
    readonly property var imgRe: /\.(jpe?g|png|webp|gif|bmp|tiff?|svg)$/i
    function openFiles(paths) {
        const bad = [];
        for (const p of paths) {
            if (p === "") continue;
            if (imgRe.test(p)) {
                if (!cur) newBoard(true);
                board.addImage(p);
            } else if (/\.json$/i.test(p)) {
                const j = readBoard(p);
                if (j && Array.isArray(j.items)) {
                    const id = "b" + Date.now().toString(36);
                    j.id = id; j.name = uniqueName(j.name || "Imported board"); j.created = Date.now(); j.modified = Date.now(); j.deleted = false; j.folder = j.folder || "";
                    const path = dir + "/" + id + ".json";
                    wr.path = path; wr.setText(JSON.stringify(j));
                    refresh();
                    openBoard({ id: id, path: path, name: j.name });
                } else bad.push(p);
            } else bad.push(p);
        }
        if (bad.length) {
            const nm = p => p.substring(p.lastIndexOf("/") + 1);
            errorText = bad.length === 1
                ? "Unsupported file type: “" + nm(bad[0]) + "” can’t be added because Freeform does not support this type of file. It accepts images (JPEG, PNG, WebP, GIF, BMP, TIFF, SVG) and Freeform boards (.json)."
                : "Unsupported file type: " + bad.length + " files can’t be added because Freeform does not support their type. It accepts images (JPEG, PNG, WebP, GIF, BMP, TIFF, SVG) and Freeform boards (.json).";
        }
    }

    // ================================================================ export
    function startExport() {
        if (!cur) return;
        save.docName = cur.name; save.folder = MacDirs.documents;
        save.formats = [{ id: "png", label: "PNG (current view)", ext: "png" }, { id: "pdf", label: "PDF (current view)", ext: "pdf" }, { id: "json", label: "Freeform board", ext: "json" }];
        save.formatIndex = 0; save.open = true;
    }
    Process { id: conv; stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text || "{}"); } catch (e) {} } } }
    function doExport(dest, fmt) {
        if (fmt === "json") { saveNow(); const j = readBoard(cur.path); wr.path = dest; wr.setText(JSON.stringify(j)); return; }
        board.grabToImage(r => {
            if (fmt === "png") r.saveToFile(dest);
            else { const tmp = Quickshell.env("HOME") + "/.cache/ishell-freeform-export.png"; r.saveToFile(tmp); conv.command = ["magick", tmp, dest]; conv.running = false; conv.running = true; }
        });
    }

    // ================================================================ IPC
    IpcHandler {
        target: "freeform"
        function open(list: string): void { app.openFiles(list.split("|")); }
        function newBoard(): void { app.newBoard(true); }
        function close(): void { app.closeBoard(); }
        function save(): void { app.saveNow(); }
    }
    IpcHandler {   // harness-only
        target: "freeform.test"
        enabled: !!Quickshell.env("ISHELL_HARNESS")
        function shot(p: string): void { winRoot.grabToImage(r => r.saveToFile(p)); }
        function state(): string { return JSON.stringify({ inBoard: app.inBoard, name: app.cur ? app.cur.name : "", items: board.count, sel: board.selCount, zoom: board.zoom, tool: board.tool, boards: app.boards.length, nav: app.nav, error: app.errorText, popup: app.popup, undo: board.canUndo, redo: board.canRedo, dir: app.dir, folders: app.folders, edit: board.editIid }); }
        function insertShape(k: string): void { board.insertShape(k); }
        function sticky(t: string): void { board.insertSticky(); if (board.editIid !== "") { board.setProp(board.editIid, "txt", t, false); board.endEdit(); } }
        function text(t: string): void { board.insertText(); if (board.editIid !== "") { board.setProp(board.editIid, "txt", t, false); board.endEdit(); } }
        function stroke(kind: string, color: string, w: real, pts: string): void { board.penKind = kind; board.penColor = color; board.penWidth = w; board.tool = "draw";
            const p = pts.split(" ").map(s => s.split(",").map(Number)); board.begin(); const q = board.centerWorld(); const xs = p.map(a => a[0] + q.x - 150), ys = p.map(a => a[1] + q.y - 80);
            const x0 = Math.min.apply(null, xs), y0 = Math.min.apply(null, ys), w2 = Math.max(1, Math.max.apply(null, xs) - x0), h2 = Math.max(1, Math.max.apply(null, ys) - y0);
            board.add({ t: "stroke", px: x0, py: y0, pw: w2, ph: h2, pts: board.normPts(xs.map((x, i) => [x, ys[i]]), x0, y0, w2, h2), stk: color, lw: w, tool: kind, fill: "none" }, false); board.modified(); board.tool = "select"; }
        function selectAll(): void { board.selectAll(); }
        function applyColor(c: string): void { board.applyColor(c); }
        function undo(): void { board.undo(); }
        function redo(): void { board.redo(); }
        function del(): void { board.del(); }
        function group(): void { board.group(); }
        function duplicate(): void { board.duplicate(); }
        function line(k: string): void { board.insertLine(k, 1); }
        function setPopup(p: string): void { app.popup = p; }
        function setDrawing(on: bool): void { app.drawing = on; board.tool = on ? "draw" : "select"; }
        function zoomIn(): void { board.zoomBy(1.25); }
        function fit(): void { board.fit(); }
        function exportTo(path: string, fmt: string): void { app.doExport(path, fmt); }
        function drop(list: string): void { app.openFiles(list.split("|")); }
        function nav(n: string): void { app.nav = n; }
        function view(v: string): void { app.viewMode = v; }
        function moveSel(dx: real, dy: real): void { board.begin(); board.moveBy(board.sel, dx, dy); board.updateConnectors(); board.modified(); }
        function rotateSel(d: real): void { board.applyProp("rot", d); }
        function resizeSel(w: real, h: real): void { board.begin(); board.eachSel((i, o) => { board.model.setProperty(i, "pw", w); board.model.setProperty(i, "ph", h); }); board.modified(); }
        function mouse(act: string, x: real, y: real, mods: int): void {
            const m = { x: x, y: y, modifiers: mods, button: Qt.LeftButton };
            if (act === "press") board.doPress(m); else if (act === "move") board.doMove(m); else if (act === "release") board.doRelease(m); else if (act === "double") board.doDouble(m);
        }
        function itemScreen(i: int): string { const o = board.model.get(i), g = board.toScreen(o.px + o.pw / 2, o.py + o.ph / 2), tl = board.toScreen(o.px, o.py), br = board.toScreen(o.px + o.pw, o.py + o.ph);
            return JSON.stringify({ cx: g.x, cy: g.y, l: tl.x, t: tl.y, r: br.x, b: br.y, rot: o.rot, px: o.px, py: o.py, pw: o.pw, ph: o.ph, t2: o.t }); }
        function tool(t: string): void { board.tool = t; app.drawing = t === "draw" || t === "eraser" || t === "fill"; }
        function pen(kind: string, color: string, w: real): void { board.penKind = kind; board.penColor = color; board.penWidth = w; }
        function reset(): void { board.reset(); }
        function serialized(): string { return JSON.stringify(board.serialize()); }
    }

    Process { id: rule; command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.ishell.freeform)$\" }, float = true, center = true, size = { 1100, 720 } })"] }
    Component.onCompleted: {
        mk.running = true; loadFolders();
        const env = Quickshell.env("ISHELL_FREEFORM_FILES");
        refresh();
        if (env) startupFiles.start();
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("ISHELL_HARNESS")) rule.running = true;
    }
    Timer { id: startupFiles; interval: 600; onTriggered: app.openFiles(Quickshell.env("ISHELL_FREEFORM_FILES").split("|")) }

    FloatingWindow {
        title: app.cur ? app.cur.name : "Freeform"
        implicitWidth: 1100; implicitHeight: 720
        color: MacStyle.window
        visible: true
        onClosed: { app.saveNow(); Qt.quit(); }

        Item {
            id: winRoot
            anchors.fill: parent
            focus: true
            Component.onCompleted: forceActiveFocus()
            Rectangle { anchors.fill: parent; color: MacStyle.window; z: -10 }

            Timer {   // harness: ISHELL_SHOT=<png>
                interval: parseInt(Quickshell.env("ISHELL_SHOT_DELAY") || "2500"); running: !!Quickshell.env("ISHELL_SHOT")
                onTriggered: shotDelay.start()
            }
            Timer { id: shotDelay; interval: 900; onTriggered: winRoot.grabToImage(r => { r.saveToFile(Quickshell.env("ISHELL_SHOT")); Qt.quit(); }) }

            Keys.onPressed: e => {
                const ctrl = (e.modifiers & Qt.ControlModifier) !== 0, shift = (e.modifiers & Qt.ShiftModifier) !== 0;
                if (ctrl && shift && e.key === Qt.Key_S) { app.startExport(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_S) { app.saveNow(); app.notice = "Saved"; noticeTimer.restart(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_O) { app.openPanel = true; e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_N) { app.newBoard(true); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_W) { if (app.cur) app.closeBoard(); else { app.saveNow(); Qt.quit(); } e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_F && !app.inBoard) { searchIn.forceActiveFocus(); e.accepted = true; }
                else if (app.inBoard && board.key(e)) e.accepted = true;
                else if (e.key === Qt.Key_Escape) { if (app.popup !== "") app.popup = ""; else if (app.inBoard && board.sel.length === 0 && board.tool === "select") app.closeBoard(); e.accepted = true; }
            }
            Keys.onReleased: e => { if (app.inBoard && board.keyUp(e)) e.accepted = true; }
            Timer { id: noticeTimer; interval: 1400; onTriggered: app.notice = "" }

            // ============================================================ sidebar
            Rectangle {
                id: side
                visible: app.sidebarOn
                width: app.sbw; height: parent.height
                color: MacStyle.sidebar
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.08) }
                Text { x: 18; y: 62; text: "Boards"; color: MacStyle.dim; font.family: app.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                Column {
                    x: 10; y: 82; width: parent.width - 20; spacing: 2
                    Repeater {
                        model: app.navItems
                        delegate: SideRow { required property var modelData; navId: modelData.id; label: modelData.label; sym: modelData.sym; col: modelData.col }
                    }
                    Item { width: 1; height: 14 }
                    Text { x: 8; text: "Folders"; color: MacStyle.dim; font.family: app.font; font.pixelSize: 12; font.weight: Font.DemiBold }
                    Item { width: 1; height: 4 }
                    SideRow { navId: "f:My Boards"; label: "My Boards"; sym: "folder"; col: "" ; folderRow: true }
                    Repeater {
                        model: app.folders
                        delegate: SideRow { required property string modelData; navId: "f:" + modelData; label: modelData; sym: "folder"; col: ""; folderRow: true }
                    }
                }
                // new folder / sidebar toggle (top right of the sidebar, like the reference)
                MacCapsule {
                    x: side.width - 8 - 36 - 8 - 36; y: 8; width: 36; radius: 18
                    MacIconButton { x: 4; y: 4; symbol: "folder.badge.plus"; iconSize: 16; tip: "New Folder"; onClicked: { newFolderIn.text = ""; app.popup = "newfolder"; newFolderIn.forceActiveFocus(); } }
                }
                MacCapsule {
                    x: side.width - 8 - 36; y: 8; width: 36; radius: 18
                    MacIconButton { x: 4; y: 4; symbol: "sidebar.left"; iconSize: 16; tip: "Hide Sidebar"; onClicked: app.sidebarOn = false }
                }
            }
            MacCapsule {   // sidebar toggle when the sidebar is hidden
                visible: !app.sidebarOn
                x: 80; y: 8; width: 36; radius: 18; z: 20
                MacIconButton { x: 4; y: 4; symbol: "sidebar.left"; iconSize: 16; tip: "Show Sidebar"; onClicked: app.sidebarOn = true }
            }

            // ============================================================ content
            Item {
                id: content
                x: app.sbw; width: parent.width - app.sbw; height: parent.height

                // ---------------- boards list / gallery
                Item {
                    id: listView
                    anchors.fill: parent
                    visible: !app.inBoard
                    // toolbar
                    Row {
                        x: app.sidebarOn ? 16 : 128; y: 8; spacing: 8
                        MacCapsule { width: 36; radius: 18; MacIconButton { x: 4; y: 4; symbol: "square.and.pencil"; iconSize: 16; tip: "New Board"; onClicked: app.newBoard(true) } }
                        MacCapsule {
                            width: 70; radius: 18
                            Rectangle { x: app.viewMode === "gallery" ? 4 : 37; y: 4; width: 29; height: 28; radius: 14; color: MacStyle.segSel; Behavior on x { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } } }
                            MacIconButton { x: 4; y: 4; width: 29; symbol: "square.grid.2x2"; iconSize: 15; tip: "As Gallery"; onClicked: app.viewMode = "gallery" }
                            MacIconButton { x: 37; y: 4; width: 29; symbol: "list.bullet"; iconSize: 15; tip: "As List"; onClicked: app.viewMode = "list" }
                        }
                    }
                    MacCapsule {
                        anchors { right: parent.right; rightMargin: 16 } y: 8
                        width: searchIn.activeFocus || app.query !== "" ? 260 : 220; radius: 18
                        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        MacIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; symbol: "magnifyingglass"; size: 14; color: MacStyle.dim }
                        TextInput {
                            id: searchIn
                            anchors { left: parent.left; leftMargin: 34; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                            color: MacStyle.text; font.family: app.font; font.pixelSize: 13; clip: true; selectionColor: MacStyle.accent
                            onTextChanged: app.query = text
                            Keys.onEscapePressed: { text = ""; winRoot.forceActiveFocus(); }
                            Text { visible: !searchIn.text; text: "Search"; color: MacStyle.dim; font: searchIn.font }
                        }
                    }
                    Text { x: 34; y: 62; text: app.navLabel(); color: MacStyle.text; font.family: app.font; font.pixelSize: 28; font.weight: Font.Bold }
                    Text { x: 34; y: 100; text: { const n = app.shown().length; return n + (n === 1 ? " board" : " boards"); } color: MacStyle.dim; font.family: app.font; font.pixelSize: 13 }
                    Text {
                        visible: app.shown().length === 0 && app.nav !== "shared"
                        anchors.centerIn: parent; text: app.nav === "deleted" ? "No Deleted Boards" : (app.query !== "" ? "No Results" : "No Boards"); color: MacStyle.dim; font.family: app.font; font.pixelSize: 17; font.weight: Font.DemiBold
                    }
                    Text {
                        visible: app.nav === "shared"; anchors.centerIn: parent; width: 300; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                        text: "No Shared Boards\nBoards shared with you appear here. Sharing needs iCloud, which iShell does not have."; color: MacStyle.dim; font.family: app.font; font.pixelSize: 13
                    }
                    // list
                    ListView {
                        id: lv
                        visible: app.viewMode === "list"
                        x: 34; y: 134; width: parent.width - 68; height: parent.height - 146
                        clip: true; boundsBehavior: Flickable.StopAtBounds
                        model: app.shown()
                        delegate: Item {
                            required property var modelData
                            width: ListView.view.width; height: 72
                            Rectangle { anchors { top: parent.top; left: parent.left; right: parent.right } height: 1; color: MacStyle.sep; opacity: 0.6 }
                            Rectangle { anchors.fill: parent; anchors.topMargin: 1; radius: 10; color: rowArea.containsMouse ? MacStyle.stripe : "transparent" }
                            Rectangle {
                                x: 12; y: 12; width: 58; height: 40; radius: 7; color: MacStyle.dark ? "#2a2a2c" : "#ffffff"; border.width: 1; border.color: MacStyle.capsuleEdge; clip: true
                                FFThumb { anchors.fill: parent; items: modelData.thumb }
                            }
                            Column {
                                x: 84; anchors.verticalCenter: parent.verticalCenter; spacing: 2; width: parent.width - 100
                                Item {
                                    width: parent.width; height: 18
                                    Text { visible: app.renaming !== modelData.id; text: modelData.name; color: MacStyle.text; font.family: app.font; font.pixelSize: 14; font.weight: Font.Bold; elide: Text.ElideRight; width: parent.width }
                                    TextInput {
                                        visible: app.renaming === modelData.id; width: parent.width; text: modelData.name; color: MacStyle.text; font.family: app.font; font.pixelSize: 14; font.weight: Font.Bold; selectionColor: MacStyle.accent
                                        onVisibleChanged: if (visible) { forceActiveFocus(); selectAll(); }
                                        onAccepted: { app.rename(modelData, text); app.renaming = ""; winRoot.forceActiveFocus(); }
                                        Keys.onEscapePressed: { app.renaming = ""; winRoot.forceActiveFocus(); }
                                        onActiveFocusChanged: if (!activeFocus && app.renaming === modelData.id) { app.rename(modelData, text); app.renaming = ""; }
                                    }
                                }
                                Text { text: app.dateText(modelData.modified); color: MacStyle.dim; font.family: app.font; font.pixelSize: 12 }
                                Row { spacing: 5
                                    MacIcon { symbol: "folder"; size: 12; color: MacStyle.dim; anchors.verticalCenter: parent.verticalCenter }
                                    Text { text: modelData.folder !== "" ? modelData.folder : "My Boards"; color: MacStyle.dim; font.family: app.font; font.pixelSize: 12 } }
                            }
                            MacIcon { visible: modelData.fav; anchors { right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter } symbol: "heart.fill"; size: 13; color: "#f23f3f" }
                            MouseArea {
                                id: rowArea; anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: m => { if (m.button === Qt.RightButton) { app.ctxBoard = modelData; app.ctxX = m.x + 34 + parent.x; app.ctxY = parent.y + m.y + 134 - lv.contentY; app.popup = "ctx"; } else if (app.renaming === "") { if (app.nav === "deleted") return; app.openBoard(modelData); } }
                            }
                        }
                    }
                    // gallery
                    GridView {
                        id: gv
                        visible: app.viewMode === "gallery"
                        x: 34; y: 134; width: parent.width - 52; height: parent.height - 146
                        cellWidth: 214; cellHeight: 196; clip: true; boundsBehavior: Flickable.StopAtBounds
                        model: app.shown()
                        delegate: Item {
                            required property var modelData
                            width: gv.cellWidth; height: gv.cellHeight
                            Rectangle { x: 0; y: 0; width: 196; height: 140; radius: 14; color: MacStyle.dark ? "#2a2a2c" : "#ffffff"; border.width: 1; border.color: MacStyle.capsuleEdge; clip: true
                                FFThumb { anchors.fill: parent; items: modelData.thumb } }
                            Text { x: 0; y: 148; width: 196; elide: Text.ElideRight; text: modelData.name; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                            Text { x: 0; y: 166; text: app.dateText(modelData.modified); color: MacStyle.dim; font.family: app.font; font.pixelSize: 12 }
                            MouseArea { anchors.fill: parent; acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: m => { if (m.button === Qt.RightButton) { app.ctxBoard = modelData; app.ctxX = m.x + parent.x + 34; app.ctxY = m.y + parent.y + 134 - gv.contentY; app.popup = "ctx"; } else if (app.nav !== "deleted") app.openBoard(modelData); } }
                        }
                    }
                }

                // ---------------- the board
                FFBoard {
                    id: board
                    anchors.fill: parent
                    visible: app.inBoard
                    onModified: if (app.inBoard) saveTimer.restart()
                    onSelectionChanged2: if (app.popup === "color" || app.popup === "format") { if (board.sel.length === 0) app.popup = ""; }
                    penColor: "#db2e2a"
                }

                // ---------------- editor chrome
                Item {
                    id: chrome
                    anchors.fill: parent
                    visible: app.inBoard
                    // top-left: back + title
                    MacCapsule {
                        x: app.sidebarOn ? 16 : 128; y: 8; width: 36; radius: 18
                        MacIconButton { x: 4; y: 4; symbol: "chevron.left"; iconSize: 16; tip: "Boards"; onClicked: app.closeBoard() }
                    }
                    Item {
                        x: (app.sidebarOn ? 16 : 128) + 36 + 10; y: 8; height: 36; width: 200
                        Text { visible: !app.titleEdit; anchors.verticalCenter: parent.verticalCenter; width: parent.width; elide: Text.ElideRight; text: app.cur ? app.cur.name : ""; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                            MouseArea { anchors.fill: parent; onClicked: app.titleEdit = true } }
                        TextInput {
                            id: titleIn; visible: app.titleEdit; anchors.verticalCenter: parent.verticalCenter; width: parent.width; text: app.cur ? app.cur.name : ""
                            color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold; selectionColor: MacStyle.accent
                            onVisibleChanged: if (visible) { forceActiveFocus(); selectAll(); }
                            onAccepted: { app.rename(app.cur, text); app.titleEdit = false; winRoot.forceActiveFocus(); }
                            Keys.onEscapePressed: { app.titleEdit = false; winRoot.forceActiveFocus(); }
                            onActiveFocusChanged: if (!activeFocus && app.titleEdit) { app.rename(app.cur, text); app.titleEdit = false; }
                        }
                    }
                    // top-centre: insert tools
                    Row {
                        id: topCenter
                        anchors.horizontalCenter: parent.horizontalCenter; y: 8; spacing: 8
                        MacCapsule { width: 36; radius: 18; MacIconButton { x: 4; y: 4; symbol: "rectangle.stack"; iconSize: 17; tip: "Sticky Note"; onClicked: { app.popup = ""; board.insertSticky(); } } }
                        MacCapsule {
                            width: 228; radius: 18
                            Rectangle { visible: app.drawing; x: 4; y: 4; width: 28; height: 28; radius: 14; color: "#0b0b0b" }
                            MacIconButton { x: 4; y: 4; symbol: "pencil.tip.crop.circle"; iconSize: 18; ink: app.drawing ? "white" : MacStyle.icon; tip: "Draw"; onClicked: { app.drawing = !app.drawing; board.tool = app.drawing ? "draw" : "select"; app.popup = ""; } }
                            MacIconButton { x: 40; y: 4; symbol: "character.textbox"; iconSize: 17; tip: "Text Box"; onClicked: { app.popup = ""; board.insertText(); } }
                            MacIconButton { x: 76; y: 4; symbol: "square.on.circle"; iconSize: 17; tip: "Shapes and Lines"; selected: app.popup === "shapes"; onClicked: app.popup = app.popup === "shapes" ? "" : "shapes" }
                            MacIconButton { x: 112; y: 4; symbol: "text.rectangle"; iconSize: 17; tip: "Frame"; onClicked: { app.popup = ""; board.insertFrame(); } }
                            MacIconButton { x: 148; y: 4; symbol: "tablecells"; iconSize: 17; tip: "Table"; onClicked: { app.popup = ""; board.insertTable(); } }
                            MacIconButton { x: 184; y: 4; symbol: "paperclip"; iconSize: 17; tip: "Photos and Files"; onClicked: { app.popup = ""; app.openPanel = true; } }
                        }
                    }
                    // top-right: share / new board
                    MacCapsule {
                        anchors { right: parent.right; rightMargin: 16 } y: 8; width: 73; radius: 18
                        MacIconButton { x: 4; y: 4; symbol: "square.and.arrow.up"; iconSize: 16; tip: "Export…"; onClicked: app.startExport() }
                        MacIconButton { x: 41; y: 4; symbol: "square.and.pencil"; iconSize: 16; tip: "New Board"; onClicked: app.newBoard(true) }
                    }
                    // bottom-left: zoom
                    MacCapsule {
                        x: 16; y: parent.height - 52; width: 176; radius: 18
                        MacIconButton { x: 6; y: 4; symbol: "minus"; iconSize: 14; tip: "Zoom Out"; onClicked: board.zoomBy(0.8) }
                        Text { x: 40; width: 60; anchors.verticalCenter: parent.verticalCenter; horizontalAlignment: Text.AlignHCenter; text: Math.round(board.zoom * 100) + "%"; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.Medium
                            MouseArea { anchors.fill: parent; onClicked: board.setZoom(1) } }
                        MacIconButton { x: 102; y: 4; symbol: "plus"; iconSize: 14; tip: "Zoom In"; onClicked: board.zoomBy(1.25) }
                        Rectangle { x: 134; y: 8; width: 1; height: 20; color: MacStyle.sep }
                        MacIconButton { x: 140; y: 4; symbol: "star.square"; iconSize: 16; tip: "Fit Board"; onClicked: board.fit() }
                    }
                    // bottom-centre: drawing capsule (marquee / pen / colour)
                    MacCapsule {
                        visible: app.drawing
                        anchors.horizontalCenter: parent.horizontalCenter; y: parent.height - 52; width: 150; radius: 18
                        Rectangle { visible: board.tool === "select"; x: 6; y: 4; width: 28; height: 28; radius: 14; color: "#0b0b0b" }
                        MacIconButton { x: 6; y: 4; symbol: "rectangle.dashed"; iconSize: 17; ink: board.tool === "select" ? "white" : MacStyle.icon; tip: "Select"; onClicked: board.tool = "select" }
                        Rectangle { visible: board.tool !== "select"; x: 44; y: 3; width: 56; height: 30; radius: 15; color: "#0b0b0b" }
                        MacIcon { x: 54; anchors.verticalCenter: parent.verticalCenter; symbol: board.tool === "eraser" ? "eraser.fill" : (board.tool === "fill" ? "paintbrush" : "pencil.tip.crop.circle"); size: 17; color: board.tool !== "select" ? "white" : MacStyle.icon }
                        MacIcon { x: 80; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.down"; size: 9; color: board.tool !== "select" ? "white" : MacStyle.icon }
                        MouseArea { x: 44; y: 3; width: 28; height: 30; onClicked: board.tool = "draw" }
                        MouseArea { x: 72; y: 3; width: 28; height: 30; onClicked: app.popup = app.popup === "pen" ? "" : "pen" }
                        Rectangle { x: 112; y: 8; width: 20; height: 20; radius: 10; color: board.penColor; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.25)
                            MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: app.popup = app.popup === "penColor" ? "" : "penColor" } }
                    }
                    // bottom-right: arrange + grid
                    MacCapsule {
                        anchors { right: parent.right; rightMargin: 16 } y: parent.height - 52; width: 76; radius: 18
                        MacIconButton { x: 4; y: 4; symbol: "point.3.connected.trianglepath.dotted"; iconSize: 16; tip: "Arrange"; selected: app.popup === "arrange"; onClicked: app.popup = app.popup === "arrange" ? "" : "arrange" }
                        MacIconButton { x: 40; y: 4; symbol: "grid"; iconSize: 16; tip: "Show Grid"; selected: board.grid; onClicked: board.grid = !board.grid }
                    }
                }
            }

            // ============================================================ popovers (over everything but the sheets)
            MouseArea { anchors.fill: parent; visible: app.popup !== "" && app.popup !== "newfolder"; z: 100; acceptedButtons: Qt.LeftButton | Qt.RightButton; onPressed: app.popup = "" }

            // pen menu (reference: thickness strip + list with the selected pen in blue)
            Rectangle {
                id: penMenu
                visible: app.popup === "pen" && app.inBoard
                z: 110; width: 236; height: 12 + 46 + 10 * 28 + 8; radius: 16
                x: content.x + content.width / 2 - 20; y: winRoot.height - 52 - height - 6
                color: MacStyle.dark ? "#2b2b2d" : "#fdfdfd"; border.width: 1; border.color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
                MacShadow { radius: 16; spread: 14; offsetY: 5; strength: 0.26 }
                MouseArea { anchors.fill: parent }
                Rectangle { x: 8; y: 8; width: parent.width - 16; height: 38; radius: 12; color: MacStyle.field }
                Row {
                    x: 12; y: 10; spacing: 4
                    Repeater {
                        model: FFPen.widths
                        Item {
                            required property real modelData; required property int index
                            width: 40; height: 34
                            Rectangle { visible: board.penWidth === modelData; anchors.fill: parent; radius: 10; color: "#0b0b0b" }
                            Rectangle { anchors.centerIn: parent; rotation: -45; width: 20; height: 1 + index * 1.6; radius: height / 2; color: board.penWidth === modelData ? "white" : MacStyle.text }
                            MouseArea { anchors.fill: parent; onClicked: board.penWidth = modelData }
                        }
                    }
                }
                Column {
                    x: 6; y: 54; width: parent.width - 12
                    Repeater {
                        model: FFPen.kinds.concat(["Fill", "Eraser"])
                        Item {
                            required property string modelData
                            readonly property bool on: (modelData === "Fill" ? board.tool === "fill" : modelData === "Eraser" ? board.tool === "eraser" : board.tool === "draw" && board.penKind === modelData)
                            width: parent.width; height: 28
                            Rectangle { visible: parent.on; anchors.fill: parent; radius: 9; color: "#3eadda" }
                            MacIcon { visible: parent.on; x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: "checkmark"; size: 12; color: "white" }
                            MacIcon { x: 32; anchors.verticalCenter: parent.verticalCenter; symbol: modelData === "Eraser" ? "eraser.fill" : (modelData === "Fill" ? "paintbrush" : "pencil.tip.crop.circle"); size: 13; color: parent.on ? "white" : MacStyle.text }
                            Text { x: 54; anchors.verticalCenter: parent.verticalCenter; text: modelData; color: parent.on ? "white" : MacStyle.text; font.family: app.font; font.pixelSize: 14 }
                            MouseArea { anchors.fill: parent; onClicked: { if (modelData === "Fill") board.tool = "fill"; else if (modelData === "Eraser") board.tool = "eraser"; else { board.penKind = modelData; board.tool = "draw"; } app.popup = ""; } }
                        }
                    }
                }
            }
            FFPalette {
                visible: app.popup === "penColor" && app.inBoard; z: 110
                x: content.x + content.width / 2 + 20; y: winRoot.height - 52 - height - 6
                current: board.penColor
                onPicked: c => { board.penColor = c; app.popup = ""; }
                showMore: false
            }
            // colour popover under the selection (reference: pencil button + palette)
            Item {
                id: selPop
                readonly property var g: board.selGeomRev
                visible: app.inBoard && board.selCount > 0 && board.tool === "select" && board.editIid === "" && !!g && board.mode !== "move" && board.mode !== "resize" && board.mode !== "rotate" && app.popup !== "pen" && app.popup !== "shapes"
                z: 90
                property point sp: g ? board.toScreen(g.x + g.w / 2, g.y + g.h) : Qt.point(0, 0)
                x: Math.max(content.x + 8, Math.min(content.x + content.width - width - 8, content.x + sp.x - width / 2))
                y: Math.max(60, Math.min(winRoot.height - 190, sp.y + 14))
                width: 156; height: 36 + 8 + 108
                Rectangle { x: (parent.width - 28) / 2; y: 0; width: 28; height: 28; radius: 14; color: MacStyle.capsule; border.width: 1; border.color: MacStyle.capsuleEdge
                    MacIcon { anchors.centerIn: parent; symbol: "pencil.tip.crop.circle"; size: 15; color: MacStyle.icon }
                    MouseArea { anchors.fill: parent; onClicked: app.popup = app.popup === "format" ? "" : "format" } }
                FFPalette { y: 36; onPicked: c => board.applyColor(c); onMoreRequested: app.popup = "format" }
            }
            // shapes
            Rectangle {
                visible: app.popup === "shapes" && app.inBoard
                z: 110; width: 4 * 56 + 24; height: Math.ceil(FFShapes.kinds.length / 4) * 56 + 24 + 74; radius: 16
                x: content.x + content.width / 2 - 16; y: 54
                color: MacStyle.dark ? "#2b2b2d" : "#fdfdfd"; border.width: 1; border.color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
                MacShadow { radius: 16; spread: 14; offsetY: 5; strength: 0.26 }
                MouseArea { anchors.fill: parent }
                Grid {
                    x: 12; y: 12; columns: 4
                    Repeater {
                        model: FFShapes.kinds
                        Item {
                            required property var modelData
                            width: 56; height: 56
                            Rectangle { anchors.fill: parent; anchors.margins: 3; radius: 10; color: sa.containsMouse ? MacStyle.capsuleHover : "transparent" }
                            Canvas { anchors.centerIn: parent; width: 30; height: 30; renderTarget: Canvas.Image
                                onPaint: { const c = getContext("2d"); c.clearRect(0, 0, 30, 30); c.translate(1, 3); FFShapes.trace(c, modelData.id, 28, 24); c.fillStyle = MacStyle.dark ? "#f2f2f7" : "#4a4a4d"; c.fill(); } }
                            MouseArea { id: sa; anchors.fill: parent; hoverEnabled: true; onClicked: { board.insertShape(modelData.id); app.popup = ""; } }
                        }
                    }
                }
                Column {
                    x: 12; y: parent.height - 74; width: parent.width - 24; spacing: 2
                    Rectangle { width: parent.width; height: 1; color: MacStyle.sep }
                    Repeater {
                        model: [{ l: "Line", k: "straight", a: 0 }, { l: "Arrow", k: "straight", a: 1 }, { l: "Curved Arrow", k: "curve", a: 1 }]
                        Item {
                            required property var modelData
                            width: parent.width; height: 22
                            Rectangle { anchors.fill: parent; radius: 7; color: la.containsMouse ? "#0069f9" : "transparent" }
                            Text { x: 10; anchors.verticalCenter: parent.verticalCenter; text: modelData.l; color: la.containsMouse ? "white" : MacStyle.text; font.family: app.font; font.pixelSize: 13 }
                            MouseArea { id: la; anchors.fill: parent; hoverEnabled: true; onClicked: { board.insertLine(modelData.k, modelData.a); app.popup = ""; } }
                        }
                    }
                }
            }
            // arrange
            MacMenuPanel {
                visible: app.popup === "arrange" && app.inBoard; z: 110
                x: winRoot.width - 16 - width; y: winRoot.height - 52 - height - 6; width: 230
                MacMenuItem { text: "Bring to Front"; enabled: board.selCount > 0; onTriggered: { board.front(); app.popup = ""; } }
                MacMenuItem { text: "Send to Back"; enabled: board.selCount > 0; onTriggered: { board.back(); app.popup = ""; } }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Group"; trailing: "Ctrl G"; enabled: board.selCount > 1; onTriggered: { board.group(); app.popup = ""; } }
                MacMenuItem { text: "Ungroup"; trailing: "Ctrl ⇧G"; enabled: board.selCount > 0; onTriggered: { board.ungroup(); app.popup = ""; } }
                MacMenuItem { text: "Lock"; enabled: board.selCount > 0; onTriggered: { board.applyProp("lock", true); app.popup = ""; } }
                MacMenuItem { text: "Unlock"; enabled: board.selCount > 0; onTriggered: { board.applyProp("lock", false); app.popup = ""; } }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Align Left"; enabled: board.selCount > 1; onTriggered: { board.align("left"); app.popup = ""; } }
                MacMenuItem { text: "Align Center"; enabled: board.selCount > 1; onTriggered: { board.align("hcenter"); app.popup = ""; } }
                MacMenuItem { text: "Align Right"; enabled: board.selCount > 1; onTriggered: { board.align("right"); app.popup = ""; } }
                MacMenuItem { text: "Align Top"; enabled: board.selCount > 1; onTriggered: { board.align("top"); app.popup = ""; } }
                MacMenuItem { text: "Align Middle"; enabled: board.selCount > 1; onTriggered: { board.align("vcenter"); app.popup = ""; } }
                MacMenuItem { text: "Align Bottom"; enabled: board.selCount > 1; onTriggered: { board.align("bottom"); app.popup = ""; } }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Duplicate"; trailing: "Ctrl D"; enabled: board.selCount > 0; onTriggered: { board.duplicate(); app.popup = ""; } }
                MacMenuItem { text: "Delete"; trailing: "⌫"; enabled: board.selCount > 0; onTriggered: { board.del(); app.popup = ""; } }
                MacMenuItem { separator: true }
                MacMenuItem { text: "Undo"; trailing: "Ctrl Z"; enabled: board.canUndo; onTriggered: { board.undo(); app.popup = ""; } }
                MacMenuItem { text: "Redo"; trailing: "Ctrl ⇧Z"; enabled: board.canRedo; onTriggered: { board.redo(); app.popup = ""; } }
            }
            // format inspector
            Rectangle {
                id: fmtPanel
                visible: app.popup === "format" && app.inBoard && board.selCount > 0
                z: 110; width: 250; height: fcol.height + 24; radius: 16
                x: winRoot.width - width - 16; y: 56
                color: MacStyle.dark ? "#2b2b2d" : "#fdfdfd"; border.width: 1; border.color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
                MacShadow { radius: 16; spread: 14; offsetY: 5; strength: 0.26 }
                MouseArea { anchors.fill: parent }
                readonly property var o: board.selGeomRev && board.sel.length ? board.get(board.sel[0]) : null
                Column {
                    id: fcol; x: 12; y: 12; width: parent.width - 24; spacing: 10
                    Text { text: "Format"; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.Bold }
                    FFPalette { width: parent.width; showMore: false; white: true; current: ""; onPicked: c => board.applyColor(c) }
                    Row { spacing: 6; visible: !!fmtPanel.o && fmtPanel.o.t !== "image"
                        FmtBtn { label: "Stroke −"; onClicked: board.bumpWidth(-1) }
                        FmtBtn { label: "Stroke +"; onClicked: board.bumpWidth(1) }
                        FmtBtn { label: "Dashed"; onClicked: board.toggleProp("dash") } }
                    Row { spacing: 6
                        FmtBtn { label: "A−"; onClicked: board.bumpFont(-2) }
                        FmtBtn { label: "A+"; onClicked: board.bumpFont(2) }
                        FmtBtn { label: "Bold"; onClicked: board.toggleProp("bold") }
                        FmtBtn { label: "Italic"; onClicked: board.toggleProp("ital") } }
                    Row { spacing: 6
                        FmtBtn { label: "Left"; onClicked: board.applyProp("al", 0) }
                        FmtBtn { label: "Center"; onClicked: board.applyProp("al", 1) }
                        FmtBtn { label: "Right"; onClicked: board.applyProp("al", 2) } }
                    Row { spacing: 6
                        FmtBtn { label: "Opacity −"; onClicked: board.applyProp("opa", Math.max(0.1, (fmtPanel.o ? fmtPanel.o.opa : 1) - 0.15)) }
                        FmtBtn { label: "Opacity +"; onClicked: board.applyProp("opa", Math.min(1, (fmtPanel.o ? fmtPanel.o.opa : 1) + 0.15)) } }
                    Row { spacing: 6; visible: !!fmtPanel.o && fmtPanel.o.t === "line"
                        FmtBtn { label: "Straight"; onClicked: board.applyProp("kind", "straight") }
                        FmtBtn { label: "Curved"; onClicked: board.applyProp("kind", "curve") }
                        FmtBtn { label: "Elbow"; onClicked: board.applyProp("kind", "elbow") } }
                    Row { spacing: 6; visible: !!fmtPanel.o && fmtPanel.o.t === "line"
                        FmtBtn { label: "No Arrow"; onClicked: board.applyProp("arrow", 0) }
                        FmtBtn { label: "Arrow"; onClicked: board.applyProp("arrow", 1) }
                        FmtBtn { label: "Both"; onClicked: board.applyProp("arrow", 2) } }
                }
            }
            // boards context menu
            MacMenuPanel {
                visible: app.popup === "ctx" && app.ctxBoard !== null; z: 110
                x: Math.min(app.ctxX + content.x, winRoot.width - width - 8); y: Math.min(app.ctxY, winRoot.height - height - 8); width: 220
                MacMenuItem { text: "Open"; visible: app.nav !== "deleted"; height: visible ? 24 : 0; onTriggered: { app.popup = ""; app.openBoard(app.ctxBoard); } }
                MacMenuItem { text: "Rename"; visible: app.nav !== "deleted"; height: visible ? 24 : 0; onTriggered: { app.renaming = app.ctxBoard.id; app.popup = ""; } }
                MacMenuItem { text: "Duplicate"; visible: app.nav !== "deleted"; height: visible ? 24 : 0; onTriggered: { app.popup = ""; app.duplicateBoard(app.ctxBoard); } }
                MacMenuItem { text: app.ctxBoard && app.ctxBoard.fav ? "Remove from Favorites" : "Add to Favorites"; visible: app.nav !== "deleted"; height: visible ? 24 : 0; onTriggered: { const b = app.ctxBoard; app.popup = ""; app.patchBoard(b, { fav: !b.fav, keepTime: true }); } }
                MacMenuItem { text: "Move to My Boards"; visible: app.nav !== "deleted"; height: visible ? 24 : 0; onTriggered: { const b = app.ctxBoard; app.popup = ""; app.patchBoard(b, { folder: "", keepTime: true }); } }
                Repeater { model: app.nav !== "deleted" ? app.folders : []
                    MacMenuItem { required property string modelData; text: "Move to " + modelData; onTriggered: { const b = app.ctxBoard; app.popup = ""; app.patchBoard(b, { folder: modelData, keepTime: true }); } } }
                MacMenuItem { separator: true; visible: app.nav !== "deleted"; height: visible ? 11 : 0 }
                MacMenuItem { text: "Delete"; visible: app.nav !== "deleted"; height: visible ? 24 : 0; onTriggered: { const b = app.ctxBoard; app.popup = ""; app.trashBoard(b); } }
                MacMenuItem { text: "Recover"; visible: app.nav === "deleted"; height: visible ? 24 : 0; onTriggered: { const b = app.ctxBoard; app.popup = ""; app.recoverBoard(b); } }
                MacMenuItem { text: "Delete Permanently…"; visible: app.nav === "deleted"; height: visible ? 24 : 0; onTriggered: { app.confirmPurge = app.ctxBoard.id; app.popup = ""; } }
            }
            // new folder
            Rectangle {
                visible: app.popup === "newfolder"; z: 120; x: 12; y: 52; width: 220; height: 62; radius: 14
                color: MacStyle.dark ? "#2b2b2d" : "#fdfdfd"; border.width: 1; border.color: MacStyle.panelEdge
                MacShadow { radius: 14; spread: 12; offsetY: 5; strength: 0.26 }
                Text { x: 14; y: 8; text: "New Folder"; color: MacStyle.dim; font.family: app.font; font.pixelSize: 11; font.weight: Font.DemiBold }
                Rectangle { x: 12; y: 28; width: parent.width - 24; height: 26; radius: 8; color: MacStyle.field
                    TextInput { id: newFolderIn; anchors { fill: parent; leftMargin: 8; rightMargin: 8 } verticalAlignment: TextInput.AlignVCenter; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; selectionColor: MacStyle.accent
                        onAccepted: { app.addFolder(text); app.popup = ""; winRoot.forceActiveFocus(); }
                        Keys.onEscapePressed: { app.popup = ""; winRoot.forceActiveFocus(); }
                        Text { visible: !newFolderIn.text; text: "Folder name"; color: MacStyle.dim; font: newFolderIn.font } } }
            }

            // saved notice
            Rectangle { visible: app.notice !== ""; z: 130; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 56 } width: nt.width + 28; height: 28; radius: 14; color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
                Text { id: nt; anchors.centerIn: parent; text: app.notice; color: MacStyle.text; font.family: app.font; font.pixelSize: 12 } }

            // ============================================================ drop
            DropArea {
                id: dropIn
                anchors.fill: parent; z: 300
                keys: ["text/uri-list"]
                onDropped: drop => {
                    const ps = drop.urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, "")));
                    drop.accept(Qt.CopyAction);
                    app.openFiles(ps);
                }
            }
            Rectangle { visible: dropIn.containsDrag; anchors.fill: parent; anchors.margins: 6; z: 301; radius: 12; color: Qt.rgba(0.04, 0.52, 1, 0.08); border.width: 3; border.color: MacStyle.accent }

            // ============================================================ sheets
            MacOpenPanel {
                shown: app.openPanel
                title: "Open"
                filter: "\\.(jpe?g|png|webp|gif|bmp|tiff?|svg|json)$"
                startDir: MacDirs.pictures
                onShownChanged: if (!shown) app.openPanel = false
                onChosen: path => app.openFiles([path])
            }
            MacSavePanel {
                id: save
                heading: "Export As"
                showKeep: false
                onAccepted: (path, format) => app.doExport(path, format)
            }
            MacDialog {
                open: app.errorText !== ""
                icon: "info.circle"
                title: "The operation can’t be completed."
                message: app.errorText
                MacPush { text: "OK"; primary: true; onClicked: app.errorText = "" }
            }
            MacDialog {
                open: app.confirmPurge !== ""
                icon: "trash"
                title: "Delete this board permanently?"
                message: "You can’t undo this action."
                MacPush { text: "Cancel"; onClicked: app.confirmPurge = "" }
                MacPush { text: "Delete"; primary: true; destructive: true; onClicked: { const id = app.confirmPurge; app.confirmPurge = ""; app.purgeBoards(app.boards.filter(b => b.id === id)); } }
            }
        }
    }

    // ================================================================ small components
    component SideRow: Item {
        id: sr
        property string navId: ""
        property string label: ""
        property string sym: ""
        property string col: ""
        property bool folderRow: false
        width: parent ? parent.width : 0; height: 30
        readonly property bool on: app.nav === navId
        Rectangle { anchors.fill: parent; radius: 9; color: sr.on ? MacStyle.sidebarSel : (sa.containsMouse ? MacStyle.sidebarHover : "transparent") }
        Rectangle { visible: !sr.folderRow; x: 8; anchors.verticalCenter: parent.verticalCenter; width: 22; height: 22; radius: 11; color: sr.col
            MacIcon { anchors.centerIn: parent; symbol: sr.sym; size: 12; color: "white" } }
        MacIcon { visible: sr.folderRow; x: 8; anchors.verticalCenter: parent.verticalCenter; symbol: "folder"; size: 17; color: "#4cabcf" }
        Text { x: 38; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 80; elide: Text.ElideRight; text: sr.label; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.Medium }
        Text { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: app.countOf(sr.navId); color: MacStyle.dim; font.family: app.font; font.pixelSize: 13 }
        MouseArea { id: sa; anchors.fill: parent; hoverEnabled: true; onClicked: { app.nav = sr.navId; if (app.inBoard) app.closeBoard(); } }
    }
    component FmtBtn: Rectangle {
        id: fb
        property string label: ""
        signal clicked()
        width: Math.max(36, t.implicitWidth + 16); height: 24; radius: 8; color: fa.pressed ? MacStyle.capsuleHover : MacStyle.field
        Text { id: t; anchors.centerIn: parent; text: fb.label; color: MacStyle.text; font.family: app.font; font.pixelSize: 12; font.weight: Font.Medium }
        MouseArea { id: fa; anchors.fill: parent; onClicked: fb.clicked() }
    }
}
