import QtQuick
import "../mac"
import "."

// The infinite board: pan / zoom, items, selection (move / resize / rotate / marquee), drawing, eraser, connectors, undo / redo, clipboard.
// Everything about the data lives here; the window chrome (toolbars, popovers, boards list) is in freeform.qml.
Item {
    id: b
    clip: true

    // ---------------- state (read by the window)
    property string tool: "select"          // select | draw | eraser | fill | line
    property string penKind: "Marker"
    property real penWidth: 7
    property string penColor: "#db2e2a"
    property string lineKind: "straight"    // straight | curve | elbow
    property int lineArrow: 1
    property bool grid: true
    property real vx: 0
    property real vy: 0
    property real zoom: 1
    property var sel: []                    // selected item ids
    property string editIid: ""
    property bool canUndo: false
    property bool canRedo: false
    readonly property int count: items.count
    readonly property int selCount: sel.length
    property bool spaceDown: false
    readonly property var defaults: ({ iid: "", t: "shape", px: 0, py: 0, pw: 140, ph: 140, rot: 0, fill: "#5ac8fa", stk: "#181617", lw: 0, txt: "", fs: 20, bold: false, ital: false,
                                       kind: "rect", tool: "Pen", pts: "", src: "", grp: "", al: 0, tcol: "#181617", opa: 1, ex: 0, ey: 0, ca: "", cb: "", ar: 0, arrow: 0, dash: false, lock: false })
    property var undoStack: []
    property var redoStack: []
    property var clipboard: []
    property string cellIid: ""
    property int cellIdx: -1
    property int serial: 0
    signal modified()
    signal selectionChanged2()
    signal imageRequested()

    ListModel { id: items }
    property alias model: items

    // ---------------- coordinates
    function toWorld(sx, sy) { return { x: (sx - vx) / zoom, y: (sy - vy) / zoom }; }
    function toScreen(wx, wy) { return { x: wx * zoom + vx, y: wy * zoom + vy }; }
    function centerWorld() { return toWorld(width / 2, height / 2); }

    // ---------------- data helpers
    function newId() { serial++; return "i" + Date.now().toString(36) + serial; }
    function mk(t, o) { const r = Object.assign({}, defaults, o || {}); r.t = t; if (!r.iid) r.iid = newId(); return r; }
    function idx(iid) { for (let i = 0; i < items.count; i++) if (items.get(i).iid === iid) return i; return -1; }
    function get(iid) { const i = idx(iid); return i < 0 ? null : items.get(i); }
    function plain(i) { const o = items.get(i), r = {}; for (const k in defaults) r[k] = o[k]; return r; }
    function serialize() { const l = []; for (let i = 0; i < items.count; i++) l.push(plain(i)); return l; }
    function snap() { return JSON.stringify(serialize()); }
    function restore(s) {
        const l = JSON.parse(s); items.clear();
        for (const o of l) items.append(Object.assign({}, defaults, o));
        sel = sel.filter(id => idx(id) >= 0);
        updateConnectors(); selectionChanged2();
    }
    function loadItems(l) {
        items.clear(); undoStack = []; redoStack = []; canUndo = false; canRedo = false; sel = []; editIid = "";
        for (const o of (l || [])) items.append(Object.assign({}, defaults, o));
        selectionChanged2();
    }
    function begin() { undoStack.push(snap()); if (undoStack.length > 120) undoStack.shift(); redoStack = []; canUndo = true; canRedo = false; }
    function undo() {
        if (!undoStack.length) return;
        endEdit(); redoStack.push(snap()); restore(undoStack.pop()); canUndo = undoStack.length > 0; canRedo = true; modified();
    }
    function redo() {
        if (!redoStack.length) return;
        endEdit(); undoStack.push(snap()); restore(redoStack.pop()); canUndo = true; canRedo = redoStack.length > 0; modified();
    }
    function setProp(iid, k, v, record) {
        const i = idx(iid); if (i < 0) return;
        if (items.get(i)[k] === v) return;
        items.setProperty(i, k, v);
        if (record !== false) modified();
        else { changedTimer.restart(); refreshSel(); }
    }
    Timer { id: changedTimer; interval: 400; onTriggered: b.modified() }
    function add(o, select) {
        const it = mk(o.t || "shape", o); items.append(it);
        if (select !== false) { sel = [it.iid]; selectionChanged2(); }
        return it.iid;
    }
    function fitImage(iid, ratio) { const i = idx(iid); if (i < 0) return; items.setProperty(i, "ar", ratio); items.setProperty(i, "ph", items.get(i).pw / ratio); modified(); }

    // ---------------- geometry of an item
    function bboxOf(o) {
        if (o.t === "line") return { x: Math.min(o.px, o.ex), y: Math.min(o.py, o.ey), w: Math.abs(o.ex - o.px), h: Math.abs(o.ey - o.py) };
        return { x: o.px, y: o.py, w: o.pw, h: o.ph };
    }
    function selBox() {
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (const id of sel) { const o = get(id); if (!o) continue; const q = bboxOf(o); x0 = Math.min(x0, q.x); y0 = Math.min(y0, q.y); x1 = Math.max(x1, q.x + q.w); y1 = Math.max(y1, q.y + q.h); }
        return x0 > x1 ? null : { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
    }
    // geometry of the selection frame: a single item keeps its rotation, a group uses the union box
    function selGeom() {
        if (!sel.length) return null;
        if (sel.length === 1) {
            const o = get(sel[0]); if (!o) return null;
            if (o.t === "line") { const q = bboxOf(o); return { x: q.x, y: q.y, w: q.w, h: q.h, rot: 0, single: true, line: true }; }
            return { x: o.px, y: o.py, w: o.pw, h: o.ph, rot: o.rot, single: true, line: false, t: o.t };
        }
        const q = selBox(); return q ? { x: q.x, y: q.y, w: q.w, h: q.h, rot: 0, single: false, line: false } : null;
    }
    function distSeg(px, py, ax, ay, bx, by) {
        const dx = bx - ax, dy = by - ay, l2 = dx * dx + dy * dy;
        let t = l2 === 0 ? 0 : ((px - ax) * dx + (py - ay) * dy) / l2; t = Math.max(0, Math.min(1, t));
        return Math.hypot(px - (ax + t * dx), py - (ay + t * dy));
    }
    function hit(wx, wy) {
        const tol = 6 / zoom;
        for (let i = items.count - 1; i >= 0; i--) {
            const o = items.get(i);
            if (o.t === "line") { if (distSeg(wx, wy, o.px, o.py, o.ex, o.ey) <= Math.max(tol, o.lw / 2 + 3 / zoom)) return i; continue; }
            if (o.t === "stroke") {
                if (wx < o.px - tol - o.lw || wy < o.py - tol - o.lw || wx > o.px + o.pw + tol + o.lw || wy > o.py + o.ph + tol + o.lw) continue;
                const p = FFPen.parse(o.pts), w = Math.max(1, o.pw), h = Math.max(1, o.ph), r = Math.max(tol, o.lw * (o.tool === "Marker" ? 0.9 : 0.5) + 3 / zoom);
                if (p.length === 1 && Math.hypot(wx - (o.px + p[0][0] * w), wy - (o.py + p[0][1] * h)) <= r) return i;
                for (let k = 1; k < p.length; k++) if (distSeg(wx, wy, o.px + p[k - 1][0] * w, o.py + p[k - 1][1] * h, o.px + p[k][0] * w, o.py + p[k][1] * h) <= r) return i;
                continue;
            }
            // rotate the point into the item's own frame
            const cx = o.px + o.pw / 2, cy = o.py + o.ph / 2, a = -o.rot * Math.PI / 180;
            const dx = wx - cx, dy = wy - cy, lx = dx * Math.cos(a) - dy * Math.sin(a) + o.pw / 2, ly = dx * Math.sin(a) + dy * Math.cos(a) + o.ph / 2;
            if (lx < 0 || ly < 0 || lx > o.pw || ly > o.ph) continue;
            if (o.t === "frame") { const m = 12 / zoom; if (lx > m && ly > m && lx < o.pw - m && ly < o.ph - m) continue; return i; }
            if (o.t === "shape" && o.fill === "none" && o.txt === "") { const m = Math.max(10, o.lw + 6) / zoom; if (lx > m && ly > m && lx < o.pw - m && ly < o.ph - m) continue; }
            if (o.t === "shape" && !FFShapes.inside(o.kind, lx / o.pw, ly / o.ph)) continue;
            return i;
        }
        return -1;
    }

    // ---------------- selection
    function groupOf(iid) {
        const o = get(iid); if (!o || o.grp === "") return [iid];
        const r = []; for (let i = 0; i < items.count; i++) if (items.get(i).grp === o.grp) r.push(items.get(i).iid); return r;
    }
    function select(ids) { sel = ids; selectionChanged2(); }
    function selectAll() { const r = []; for (let i = 0; i < items.count; i++) r.push(items.get(i).iid); select(r); }
    function endEdit() { if (editIid !== "") { const id = editIid; editIid = ""; const o = get(id); if (o && o.t === "text" && o.txt.trim() === "") { const i = idx(id); items.remove(i); sel = []; selectionChanged2(); } modified(); } }
    function startEdit(iid) {
        const o = get(iid); if (!o || !(o.t === "text" || o.t === "sticky" || o.t === "shape" || o.t === "frame")) return;
        begin(); select([iid]); editIid = iid;
    }

    // ---------------- inserting
    function nextSpot(w, h) { const c = centerWorld(), n = items.count % 6; return { x: c.x - w / 2 + n * 18, y: c.y - h / 2 + n * 18 }; }
    function insertShape(kind) { const s = nextSpot(150, 150); begin(); add({ t: "shape", kind: kind, px: s.x, py: s.y, pw: 150, ph: kind === "rect" || kind === "roundrect" ? 110 : 150, fill: "#5ac8fa" }); modified(); }
    function insertSticky() { const s = nextSpot(180, 180); begin(); const id = add({ t: "sticky", px: s.x, py: s.y, pw: 180, ph: 180, fill: "#fbe16c", ital: true, bold: true, fs: 22, al: 1 }); modified(); startEditNoBegin(id); }
    function startEditNoBegin(id) { select([id]); editIid = id; }
    function insertText() { const s = nextSpot(260, 40); begin(); const id = add({ t: "text", px: s.x, py: s.y, pw: 260, ph: 40, fs: 28, fill: "none" }); startEditNoBegin(id); }
    function insertTextAt(x, y) { begin(); const id = add({ t: "text", px: x - 4, py: y - 14, pw: 260, ph: 40, fs: 28, fill: "none" }); startEditNoBegin(id); }
    function insertFrame() { const s = nextSpot(360, 240); begin(); add({ t: "frame", px: s.x, py: s.y, pw: 360, ph: 240, fill: "none", stk: "#8a8a8e", lw: 2 }); modified(); }
    function insertLine(kind, arrow) {
        const c = centerWorld(); begin();
        add({ t: "line", px: c.x - 90, py: c.y, ex: c.x + 90, ey: c.y, stk: "#181617", lw: 3, kind: kind || "straight", arrow: arrow === undefined ? 1 : arrow }); modified();
    }
    function addImage(path, at) {
        const c = at || centerWorld(); begin();
        add({ t: "image", src: path, px: c.x - 150, py: c.y - 100, pw: 300, ph: 200, ar: 0, fill: "none" }); modified();
    }

    function insertTable() {
        const s = nextSpot(360, 150); begin();
        add({ t: "table", kind: "3x3", pw: 360, ph: 150, fill: "#ffffff", stk: "#8a8a8e", lw: 1, fs: 16, txt: JSON.stringify(["", "", "", "", "", "", "", "", ""]), px: s.x, py: s.y }); modified();
    }
    function startCell(iid, k) { begin(); select([iid]); editIid = ""; cellIid = iid; cellIdx = k; }
    function endCell() { cellIid = ""; cellIdx = -1; modified(); }
    function lockedSel() { for (const id of sel) { const o = get(id); if (o && o.lock) return true; } return false; }
    function tableCellAt(o, wx, wy) {
        const a = -o.rot * Math.PI / 180, cx = o.px + o.pw / 2, cy = o.py + o.ph / 2, dx = wx - cx, dy = wy - cy;
        const lx = dx * Math.cos(a) - dy * Math.sin(a) + o.pw / 2, ly = dx * Math.sin(a) + dy * Math.cos(a) + o.ph / 2;
        const rc = o.kind.split("x").map(Number), r = Math.max(0, Math.min(rc[0] - 1, Math.floor(ly / (o.ph / rc[0])))), c = Math.max(0, Math.min(rc[1] - 1, Math.floor(lx / (o.pw / rc[1]))));
        return r * rc[1] + c;
    }

    // ---------------- edit operations on the selection
    function eachSel(fn) { for (const id of sel) { const i = idx(id); if (i >= 0) fn(i, items.get(i)); } }
    function applyColor(c) {
        begin();
        eachSel((i, o) => {
            if (o.t === "shape" || o.t === "sticky") items.setProperty(i, "fill", c);
            else if (o.t === "text") items.setProperty(i, "tcol", c);
            else items.setProperty(i, "stk", c);
        });
        modified();
    }
    function applyProp(k, v) { begin(); eachSel((i, o) => items.setProperty(i, k, v)); modified(); }
    function toggleProp(k) { begin(); const first = sel.length ? get(sel[0]) : null; const v = first ? !first[k] : true; eachSel((i, o) => items.setProperty(i, k, v)); modified(); }
    function bumpFont(d) { begin(); eachSel((i, o) => items.setProperty(i, "fs", Math.max(8, Math.min(200, o.fs + d)))); modified(); }
    function bumpWidth(d) { begin(); eachSel((i, o) => items.setProperty(i, "lw", Math.max(0, Math.min(40, o.lw + d)))); modified(); }
    function del() {
        if (!sel.length) return;
        endEdit();
        const gone = {}; for (const id of sel) { const o = get(id); if (o && !o.lock) gone[id] = true; }
        if (!Object.keys(gone).length) return;
        begin();
        for (let i = items.count - 1; i >= 0; i--) if (gone[items.get(i).iid]) items.remove(i);
        for (let i = 0; i < items.count; i++) { const o = items.get(i); if (o.t === "line") { if (gone[o.ca]) items.setProperty(i, "ca", ""); if (gone[o.cb]) items.setProperty(i, "cb", ""); } }
        sel = []; selectionChanged2(); modified();
    }
    function copy() { clipboard = sel.map(id => plain(idx(id))); }
    function cut() { copy(); del(); }
    function paste() {
        if (!clipboard.length) return;
        begin(); const map = {}, ids = [];
        for (const o of clipboard) { map[o.iid] = newId(); }
        const gmap = {};
        for (const o of clipboard) {
            const n = Object.assign({}, o, { iid: map[o.iid] });
            if (n.t === "line") { n.px += 24; n.py += 24; n.ex += 24; n.ey += 24; n.ca = map[n.ca] || ""; n.cb = map[n.cb] || ""; } else { n.px += 24; n.py += 24; }
            if (n.grp !== "") { gmap[n.grp] = gmap[n.grp] || ("g" + newId()); n.grp = gmap[n.grp]; }
            items.append(n); ids.push(n.iid);
        }
        clipboard = clipboard.map(o => Object.assign({}, o, o.t === "line" ? { px: o.px + 24, py: o.py + 24, ex: o.ex + 24, ey: o.ey + 24 } : { px: o.px + 24, py: o.py + 24 }));
        select(ids); modified();
    }
    function duplicate() { copy(); paste(); }
    function group() { if (sel.length < 2) return; begin(); const g = "g" + newId(); eachSel((i, o) => items.setProperty(i, "grp", g)); modified(); }
    function ungroup() { begin(); eachSel((i, o) => items.setProperty(i, "grp", "")); modified(); }
    function front() { if (!sel.length) return; begin(); for (const id of sel) { const i = idx(id); items.move(i, items.count - 1, 1); } modified(); }
    function back() { if (!sel.length) return; begin(); for (const id of sel.slice().reverse()) { const i = idx(id); items.move(i, 0, 1); } modified(); }
    function align(mode) {
        if (sel.length < 2) return; begin();
        const q = selBox();
        eachSel((i, o) => {
            const r = bboxOf(o);
            let mx = 0, my = 0;
            if (mode === "left") mx = q.x - r.x; else if (mode === "right") mx = q.x + q.w - (r.x + r.w); else if (mode === "hcenter") mx = q.x + q.w / 2 - (r.x + r.w / 2);
            if (mode === "top") my = q.y - r.y; else if (mode === "bottom") my = q.y + q.h - (r.y + r.h); else if (mode === "vcenter") my = q.y + q.h / 2 - (r.y + r.h / 2);
            items.setProperty(i, "px", o.px + mx); items.setProperty(i, "py", o.py + my);
            if (o.t === "line") { items.setProperty(i, "ex", o.ex + mx); items.setProperty(i, "ey", o.ey + my); }
        });
        updateConnectors(); modified();
    }
    function nudge(dx, dy) { if (!sel.length || lockedSel()) return; begin(); moveBy(sel, dx, dy); updateConnectors(); modified(); }
    function moveBy(ids, dx, dy) {
        for (const id of ids) { const i = idx(id); if (i < 0) continue; const o = items.get(i);
            items.setProperty(i, "px", o.px + dx); items.setProperty(i, "py", o.py + dy);
            if (o.t === "line") { items.setProperty(i, "ex", o.ex + dx); items.setProperty(i, "ey", o.ey + dy); } }
    }

    // ---------------- connectors: a line end attached to an item follows it
    function anchorPoint(o, tx, ty) {
        const cx = o.px + o.pw / 2, cy = o.py + o.ph / 2, dx = tx - cx, dy = ty - cy;
        if (dx === 0 && dy === 0) return { x: cx, y: cy };
        const sx = dx !== 0 ? (o.pw / 2) / Math.abs(dx) : 1e9, sy = dy !== 0 ? (o.ph / 2) / Math.abs(dy) : 1e9, s = Math.min(sx, sy);
        return { x: cx + dx * s, y: cy + dy * s };
    }
    function updateConnectors() {
        for (let i = 0; i < items.count; i++) {
            const o = items.get(i); if (o.t !== "line" || (o.ca === "" && o.cb === "")) continue;
            const A = o.ca !== "" ? get(o.ca) : null, B = o.cb !== "" ? get(o.cb) : null;
            let ax = o.px, ay = o.py, bx = o.ex, by = o.ey;
            const ac = A ? { x: A.px + A.pw / 2, y: A.py + A.ph / 2 } : { x: ax, y: ay }, bc = B ? { x: B.px + B.pw / 2, y: B.py + B.ph / 2 } : { x: bx, y: by };
            if (A) { const p = anchorPoint(A, bc.x, bc.y); ax = p.x; ay = p.y; }
            if (B) { const p = anchorPoint(B, ac.x, ac.y); bx = p.x; by = p.y; }
            if (ax !== o.px) items.setProperty(i, "px", ax); if (ay !== o.py) items.setProperty(i, "py", ay);
            if (bx !== o.ex) items.setProperty(i, "ex", bx); if (by !== o.ey) items.setProperty(i, "ey", by);
        }
    }
    function attachTarget(wx, wy, selfId) {
        for (let i = items.count - 1; i >= 0; i--) {
            const o = items.get(i);
            if (o.iid === selfId || o.t === "line" || o.t === "stroke") continue;
            if (wx >= o.px && wx <= o.px + o.pw && wy >= o.py && wy <= o.py + o.ph) return o.iid;
        }
        return "";
    }

    // ---------------- view
    function zoomAt(f, sx, sy) {
        const nz = Math.max(0.1, Math.min(4, zoom * f)), w = toWorld(sx, sy);
        zoom = nz; vx = sx - w.x * nz; vy = sy - w.y * nz;
    }
    function zoomBy(f) { zoomAt(f, width / 2, height / 2); }
    function setZoom(z) { zoomAt(z / zoom, width / 2, height / 2); }
    function fit() {
        if (!items.count) { zoom = 1; vx = width / 2; vy = height / 2; return; }
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (let i = 0; i < items.count; i++) { const q = bboxOf(items.get(i)); x0 = Math.min(x0, q.x); y0 = Math.min(y0, q.y); x1 = Math.max(x1, q.x + q.w); y1 = Math.max(y1, q.y + q.h); }
        const z = Math.max(0.1, Math.min(1.5, Math.min((width - 120) / Math.max(1, x1 - x0), (height - 200) / Math.max(1, y1 - y0))));
        zoom = z; vx = width / 2 - (x0 + x1) / 2 * z; vy = height / 2 - (y0 + y1) / 2 * z;
    }
    function reset() { zoom = 1; vx = width / 2; vy = height / 2; }
    function viewState() { return { x: vx, y: vy, z: zoom }; }
    function setView(v) { if (v && v.z) { zoom = v.z; vx = v.x; vy = v.y; } else reset(); }

    // ================================================================ painting
    Rectangle { anchors.fill: parent; color: MacStyle.dark ? "#1c1c1e" : "#fdfdfd" }
    Canvas {   // dot grid
        id: gridCv
        anchors.fill: parent
        visible: b.grid
        renderTarget: Canvas.Image
        readonly property real sp: 20 * b.zoom
        onSpChanged: requestPaint()
        Connections { target: b; function onVxChanged() { gridCv.requestPaint(); } function onVyChanged() { gridCv.requestPaint(); } }
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"); c.clearRect(0, 0, width, height);
            let s = sp; if (s < 6) return; while (s < 10) s *= 2;
            c.fillStyle = MacStyle.dark ? "rgba(255,255,255,0.20)" : "rgba(0,0,0,0.20)";
            const r = Math.max(0.9, Math.min(1.6, b.zoom * 1.1));
            const ox = ((b.vx % s) + s) % s, oy = ((b.vy % s) + s) % s;
            for (let x = ox; x < width; x += s) for (let y = oy; y < height; y += s) c.fillRect(x - r / 2, y - r / 2, r, r);
        }
    }

    Item {
        id: world
        x: b.vx; y: b.vy; scale: b.zoom; transformOrigin: Item.TopLeft
        width: 1; height: 1
        Repeater {
            model: items
            FFItem { board: b }
        }
        // live pen stroke
        Canvas {
            id: liveCv
            property var pts: []
            property real bx: 0; property real by: 0; property real bw: 1; property real bh: 1
            x: bx; y: by; width: Math.max(1, bw); height: Math.max(1, bh)
            visible: pts.length > 0
            renderTarget: Canvas.Image
            onPaint: { const c = getContext("2d"); c.clearRect(0, 0, width, height); if (pts.length) FFPen.paint(c, b.normPts(pts, bx, by, width, height), b.penKind, b.penColor, b.penWidth, width, height); }
        }
        // selection frame (single item: rotated with it)
        Item {
            id: selFrame
            readonly property var g: b.sel.length ? b.selGeomRev : null
            visible: !!g && b.tool === "select" && b.editIid === "" && b.mode !== "draw"
            x: g ? g.x : 0; y: g ? g.y : 0; width: g ? g.w : 0; height: g ? g.h : 0
            rotation: g ? g.rot : 0
            Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1.5 / b.zoom; border.color: MacStyle.accent; visible: !!selFrame.g && !selFrame.g.line }
            Repeater {
                model: selFrame.g && !selFrame.g.line ? b.handlePts : []
                Rectangle {
                    required property var modelData
                    visible: !(selFrame.g && selFrame.g.t === "text" && modelData.hy !== 0)
                    width: 10 / b.zoom; height: width; radius: width / 2
                    x: (modelData.hx + 1) * selFrame.width / 2 - width / 2; y: (modelData.hy + 1) * selFrame.height / 2 - height / 2
                    color: "white"; border.width: 1.5 / b.zoom; border.color: MacStyle.accent
                }
            }
            Rectangle {   // rotate knob
                visible: !!selFrame.g && selFrame.g.single && !selFrame.g.line
                width: 10 / b.zoom; height: width; radius: width / 2; x: selFrame.width / 2 - width / 2; y: -26 / b.zoom - height / 2
                color: "white"; border.width: 1.5 / b.zoom; border.color: MacStyle.accent
            }
        }
        // line end handles
        Repeater {
            model: b.sel.length === 1 && b.tool === "select" && b.lineSel ? 2 : 0
            Rectangle {
                required property int index
                readonly property var o: b.lineSel
                width: 11 / b.zoom; height: width; radius: width / 2; color: "white"; border.width: 1.5 / b.zoom; border.color: MacStyle.accent
                x: (index === 0 ? o.px : o.ex) - width / 2; y: (index === 0 ? o.py : o.ey) - height / 2
            }
        }
    }
    readonly property var handlePts: [{ hx: -1, hy: -1 }, { hx: 0, hy: -1 }, { hx: 1, hy: -1 }, { hx: 1, hy: 0 }, { hx: 1, hy: 1 }, { hx: 0, hy: 1 }, { hx: -1, hy: 1 }, { hx: -1, hy: 0 }]
    // selection geometry kept as a property so the frame repaints on every change
    property var selGeomRev: null
    property var lineSel: null
    function refreshSel() { selGeomRev = selGeom(); const o = sel.length === 1 ? get(sel[0]) : null; lineSel = o && o.t === "line" ? { px: o.px, py: o.py, ex: o.ex, ey: o.ey } : null; }
    onSelChanged: refreshSel()
    onModified: refreshSel()

    // marquee
    Rectangle { id: marq; visible: false; color: Qt.rgba(0, 0.48, 1, 0.08); border.width: 1; border.color: MacStyle.accent }

    function normPts(pts, bx, by, w, h) {
        return pts.map(p => ((p[0] - bx) / Math.max(1, w)).toFixed(4) + "," + ((p[1] - by) / Math.max(1, h)).toFixed(4)).join(" ");
    }

    // ================================================================ mouse
    property string mode: "none"
    property var drag: null
    property bool moved: false

    function handleAt(sx, sy) {
        const g = selGeom(); if (!g || tool !== "select" || lockedSel()) return null;
        const w = toWorld(sx, sy), tol = 9 / zoom;
        if (g.line) {
            const o = get(sel[0]);
            if (Math.hypot(w.x - o.px, w.y - o.py) <= tol) return { kind: "end", which: 0 };
            if (Math.hypot(w.x - o.ex, w.y - o.ey) <= tol) return { kind: "end", which: 1 };
            return null;
        }
        const a = -g.rot * Math.PI / 180, cx = g.x + g.w / 2, cy = g.y + g.h / 2, dx = w.x - cx, dy = w.y - cy;
        const lx = dx * Math.cos(a) - dy * Math.sin(a), ly = dx * Math.sin(a) + dy * Math.cos(a);
        if (g.single && Math.hypot(lx, ly + g.h / 2 + 26 / zoom) <= tol) return { kind: "rotate" };
        for (const h of handlePts) {
            if (g.t === "text" && h.hy !== 0) continue;
            if (Math.hypot(lx - h.hx * g.w / 2, ly - h.hy * g.h / 2) <= tol) return { kind: "resize", hx: h.hx, hy: h.hy };
        }
        return null;
    }
    function startDrag(kind, extra, sx, sy) {
        const w = toWorld(sx, sy);
        const orig = {}; for (const id of sel) { orig[id] = plain(idx(id)); }
        drag = Object.assign({ kind: kind, sx: sx, sy: sy, wx: w.x, wy: w.y, orig: orig, geom: selGeom() }, extra || {});
        mode = kind; moved = false;
    }

    MouseArea {
        id: ma
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.MiddleButton
        cursorShape: b.mode === "pan" || b.spaceDown ? Qt.ClosedHandCursor : (b.tool === "select" ? Qt.ArrowCursor : b.tool === "eraser" ? Qt.PointingHandCursor : Qt.CrossCursor)
        property bool dbl: false
        onWheel: w => {
            const ctrl = (w.modifiers & Qt.ControlModifier) !== 0 || (w.modifiers & Qt.MetaModifier) !== 0;
            if (ctrl) { b.zoomAt(Math.exp((w.angleDelta.y || w.pixelDelta.y) / 500), w.x, w.y); }
            else if (w.modifiers & Qt.ShiftModifier) { b.vx += (w.angleDelta.y || w.angleDelta.x) / 2; }
            else { b.vx += w.pixelDelta.x !== 0 ? w.pixelDelta.x : w.angleDelta.x / 2; b.vy += w.pixelDelta.y !== 0 ? w.pixelDelta.y : w.angleDelta.y / 2; }
        }
        onPressed: m => b.doPress(m)
        onPositionChanged: m => b.doMove(m)
        onReleased: m => b.doRelease(m)
        onDoubleClicked: m => b.doDouble(m)
        onClicked: m => {
            if (b.tool === "text") { const w = b.toWorld(m.x, m.y); b.insertTextAt(w.x, w.y); b.tool = "select"; }
        }
    }
    Timer { id: changedTimer2; interval: 300; onTriggered: b.modified() }

    function doPress(m) {
            b.forceActiveFocus();
            const shift = (m.modifiers & Qt.ShiftModifier) !== 0;
            if (m.button === Qt.MiddleButton || b.spaceDown) { b.drag = { sx: m.x, sy: m.y, vx: b.vx, vy: b.vy }; b.mode = "pan"; return; }
            const w = b.toWorld(m.x, m.y);
            if (b.cellIid !== "") b.endCell();
            if (b.editIid !== "") { const i = b.hit(w.x, w.y); if (i < 0 || items.get(i).iid !== b.editIid) b.endEdit(); else return; }
            if (b.tool === "draw") { b.mode = "draw"; liveCv.pts = [[w.x, w.y]]; b.updateLive(); return; }
            if (b.tool === "eraser") { b.begin(); b.mode = "erase"; b.eraseAt(w.x, w.y); return; }
            if (b.tool === "fill") { const i = b.hit(w.x, w.y); if (i >= 0) { const o = items.get(i); if (o.t === "shape" || o.t === "sticky") { b.begin(); items.setProperty(i, "fill", b.penColor); b.modified(); } } return; }
            if (b.tool === "line") {
                b.begin(); const att = b.attachTarget(w.x, w.y, "");
                const id = b.add({ t: "line", px: w.x, py: w.y, ex: w.x, ey: w.y, stk: "#181617", lw: 3, kind: b.lineKind, arrow: b.lineArrow, ca: att }, true);
                b.updateConnectors(); b.startDrag("end", { which: 1, id: id, fresh: true }, m.x, m.y); b.moved = true; return;
            }
            // select tool
            const hnd = b.handleAt(m.x, m.y);
            if (hnd) {
                if (hnd.kind === "end") b.startDrag("end", { which: hnd.which, id: b.sel[0] }, m.x, m.y);
                else b.startDrag(hnd.kind, { hx: hnd.hx, hy: hnd.hy }, m.x, m.y);
                return;
            }
            const i = b.hit(w.x, w.y);
            if (i >= 0) {
                const id = items.get(i).iid, ids = b.groupOf(id);
                if (shift) { const has = b.sel.indexOf(id) >= 0; b.select(has ? b.sel.filter(x => ids.indexOf(x) < 0) : b.sel.concat(ids.filter(x => b.sel.indexOf(x) < 0))); if (has) return; }
                else if (b.sel.indexOf(id) < 0) b.select(ids);
                if (!b.lockedSel()) b.startDrag("move", {}, m.x, m.y);
            } else {
                if (!shift) b.select([]);
                b.drag = { sx: m.x, sy: m.y, base: shift ? b.sel.slice() : [] }; b.mode = "marquee";
            }
        }
    function doMove(m) {
            if (b.mode === "none") return;
            const w = b.toWorld(m.x, m.y);
            if (b.mode === "pan") { b.vx = b.drag.vx + m.x - b.drag.sx; b.vy = b.drag.vy + m.y - b.drag.sy; return; }
            if (b.mode === "draw") { const p = liveCv.pts, l = p[p.length - 1]; if (Math.hypot(w.x - l[0], w.y - l[1]) >= 1.5 / b.zoom) { p.push([w.x, w.y]); b.updateLive(); } return; }
            if (b.mode === "erase") { b.eraseAt(w.x, w.y); return; }
            if (b.mode === "marquee") {
                const x0 = Math.min(b.drag.sx, m.x), y0 = Math.min(b.drag.sy, m.y), x1 = Math.max(b.drag.sx, m.x), y1 = Math.max(b.drag.sy, m.y);
                marq.x = x0; marq.y = y0; marq.width = x1 - x0; marq.height = y1 - y0; marq.visible = true;
                const a = b.toWorld(x0, y0), c = b.toWorld(x1, y1), r = b.drag.base.slice();
                for (let i = 0; i < items.count; i++) { const o = items.get(i), q = b.bboxOf(o);
                    if (q.x < c.x && q.x + q.w > a.x && q.y < c.y && q.y + q.h > a.y) for (const id of b.groupOf(o.iid)) if (r.indexOf(id) < 0) r.push(id); }
                b.sel = r; return;
            }
            const d = b.drag;
            if (!b.moved && Math.hypot(m.x - d.sx, m.y - d.sy) < 3) return;
            if (!b.moved) { if (!d.fresh) b.begin(); b.moved = true; }
            const dx = w.x - d.wx, dy = w.y - d.wy;
            if (d.kind === "move") {
                for (const id in d.orig) { const o = d.orig[id], i = b.idx(id); if (i < 0) continue;
                    items.setProperty(i, "px", o.px + dx); items.setProperty(i, "py", o.py + dy);
                    if (o.t === "line") { items.setProperty(i, "ex", o.ex + dx); items.setProperty(i, "ey", o.ey + dy); items.setProperty(i, "ca", ""); items.setProperty(i, "cb", ""); } }
                b.updateConnectors();
            } else if (d.kind === "end") {
                const i = b.idx(d.id); if (i < 0) return;
                const att = b.attachTarget(w.x, w.y, d.id);
                if (d.which === 0) { items.setProperty(i, "px", w.x); items.setProperty(i, "py", w.y); items.setProperty(i, "ca", att); }
                else { items.setProperty(i, "ex", w.x); items.setProperty(i, "ey", w.y); items.setProperty(i, "cb", att); }
                b.updateConnectors();
            } else if (d.kind === "rotate") {
                const g = d.geom, cx = g.x + g.w / 2, cy = g.y + g.h / 2;
                let a = Math.atan2(w.y - cy, w.x - cx) * 180 / Math.PI + 90; if (m.modifiers & Qt.ShiftModifier) a = Math.round(a / 15) * 15;
                const i = b.idx(b.sel[0]); items.setProperty(i, "rot", ((a % 360) + 360) % 360);
            } else if (d.kind === "resize") b.doResize(d, w, m);
            changedTimer2.restart(); b.refreshSel();
        }
    function doRelease(m) {
            if (b.mode === "draw") b.finishStroke();
            else if (b.mode === "marquee") { marq.visible = false; b.selectionChanged2(); }
            else if (b.mode === "erase") b.modified();
            else if (b.moved) { b.modified(); }
            else if (b.mode === "end" && !b.moved) { }
            b.mode = "none"; b.drag = null; b.moved = false;
            if (b.tool === "line" && b.sel.length) { b.tool = "select"; }
            b.refreshSel();
        }
    function doDouble(m) {
            if (b.tool !== "select") return;
            const w = b.toWorld(m.x, m.y), i = b.hit(w.x, w.y);
            if (i >= 0 && items.get(i).t === "table") b.startCell(items.get(i).iid, b.tableCellAt(items.get(i), w.x, w.y));
            else if (i >= 0) b.startEdit(items.get(i).iid);
            else b.insertTextAt(w.x, w.y);
        }
    function doResize(d, w, m) {
        const g = d.geom;
        if (g.single) {
            const o0 = d.orig[sel[0]], i = idx(sel[0]), a = o0.rot * Math.PI / 180;
            const cx = o0.px + o0.pw / 2, cy = o0.py + o0.ph / 2, dx = w.x - cx, dy = w.y - cy;
            const lx = dx * Math.cos(-a) - dy * Math.sin(-a), ly = dx * Math.sin(-a) + dy * Math.cos(-a);
            let nw = o0.pw, nh = o0.ph, ox = 0, oy = 0;
            if (d.hx !== 0) { nw = Math.max(12, d.hx * lx + o0.pw / 2); ox = -d.hx * o0.pw / 2 + d.hx * nw / 2; }
            if (d.hy !== 0) { nh = Math.max(12, d.hy * ly + o0.ph / 2); oy = -d.hy * o0.ph / 2 + d.hy * nh / 2; }
            const keep = o0.t === "image" || (m.modifiers & Qt.ShiftModifier) || o0.t === "sticky" && false;
            if (keep && d.hx !== 0 && d.hy !== 0) { const r = o0.pw / o0.ph; nh = nw / r; oy = -d.hy * o0.ph / 2 + d.hy * nh / 2; }
            else if (keep && d.hx !== 0) { nh = nw * o0.ph / o0.pw; }
            const ncx = cx + ox * Math.cos(a) - oy * Math.sin(a), ncy = cy + ox * Math.sin(a) + oy * Math.cos(a);
            items.setProperty(i, "pw", nw); items.setProperty(i, "ph", nh); items.setProperty(i, "px", ncx - nw / 2); items.setProperty(i, "py", ncy - nh / 2);
            updateConnectors(); return;
        }
        // group: scale every item inside the union box
        const q = g; let nx = q.x, ny = q.y, nw = q.w, nh = q.h;
        if (d.hx > 0) nw = Math.max(20, w.x - q.x); else if (d.hx < 0) { nw = Math.max(20, q.x + q.w - w.x); nx = q.x + q.w - nw; }
        if (d.hy > 0) nh = Math.max(20, w.y - q.y); else if (d.hy < 0) { nh = Math.max(20, q.y + q.h - w.y); ny = q.y + q.h - nh; }
        const sx = nw / q.w, sy = nh / q.h;
        for (const id in d.orig) { const o = d.orig[id], i = idx(id); if (i < 0) continue;
            items.setProperty(i, "px", nx + (o.px - q.x) * sx); items.setProperty(i, "py", ny + (o.py - q.y) * sy);
            if (o.t === "line") { items.setProperty(i, "ex", nx + (o.ex - q.x) * sx); items.setProperty(i, "ey", ny + (o.ey - q.y) * sy); }
            else { items.setProperty(i, "pw", o.pw * sx); items.setProperty(i, "ph", o.t === "text" ? o.ph : o.ph * sy); } }
        updateConnectors();
    }

    // ---------------- drawing / erasing
    function updateLive() {
        const p = liveCv.pts; let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (const q of p) { x0 = Math.min(x0, q[0]); y0 = Math.min(y0, q[1]); x1 = Math.max(x1, q[0]); y1 = Math.max(y1, q[1]); }
        liveCv.bx = x0; liveCv.by = y0; liveCv.bw = Math.max(1, x1 - x0); liveCv.bh = Math.max(1, y1 - y0); liveCv.requestPaint();
    }
    function finishStroke() {
        const p = liveCv.pts; if (!p.length) return;
        begin();
        const w = Math.max(1, liveCv.bw), h = Math.max(1, liveCv.bh);
        add({ t: "stroke", px: liveCv.bx, py: liveCv.by, pw: w, ph: h, pts: normPts(p, liveCv.bx, liveCv.by, w, h), stk: penColor, lw: penWidth, tool: penKind, fill: "none" }, false);
        liveCv.pts = []; modified();
    }
    function eraseAt(wx, wy) {
        const i = hit(wx, wy);
        if (i >= 0 && items.get(i).t === "stroke") { items.remove(i); modified(); }
    }

    // ---------------- keys (called from the window)
    function key(e) {
        const ctrl = (e.modifiers & Qt.ControlModifier) !== 0, shift = (e.modifiers & Qt.ShiftModifier) !== 0;
        if (editIid !== "" || cellIid !== "") return false;
        const step = shift ? 10 : 1;
        if (ctrl && e.key === Qt.Key_Z) { if (shift) redo(); else undo(); return true; }
        if (ctrl && e.key === Qt.Key_Y) { redo(); return true; }
        if (ctrl && e.key === Qt.Key_A) { selectAll(); return true; }
        if (ctrl && e.key === Qt.Key_C) { copy(); return true; }
        if (ctrl && e.key === Qt.Key_X) { cut(); return true; }
        if (ctrl && e.key === Qt.Key_V) { paste(); return true; }
        if (ctrl && e.key === Qt.Key_D) { duplicate(); return true; }
        if (ctrl && e.key === Qt.Key_G) { if (shift) ungroup(); else group(); return true; }
        if (ctrl && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) { zoomBy(1.25); return true; }
        if (ctrl && e.key === Qt.Key_Minus) { zoomBy(0.8); return true; }
        if (ctrl && e.key === Qt.Key_0) { setZoom(1); return true; }
        if (e.key === Qt.Key_Delete || e.key === Qt.Key_Backspace) { del(); return true; }
        if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { if (sel.length === 1) { startEdit(sel[0]); return true; } }
        if (e.key === Qt.Key_Escape) { select([]); tool = "select"; return true; }
        if (e.key === Qt.Key_Left) { nudge(-step, 0); return true; }
        if (e.key === Qt.Key_Right) { nudge(step, 0); return true; }
        if (e.key === Qt.Key_Up) { nudge(0, -step); return true; }
        if (e.key === Qt.Key_Down) { nudge(0, step); return true; }
        if (e.key === Qt.Key_Space && !e.isAutoRepeat) { spaceDown = true; return true; }
        return false;
    }
    function keyUp(e) { if (e.key === Qt.Key_Space && !e.isAutoRepeat) { spaceDown = false; return true; } return false; }
    Component.onCompleted: { vx = width / 2; vy = height / 2; }
}
