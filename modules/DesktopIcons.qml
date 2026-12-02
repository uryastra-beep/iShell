import QtQuick
import Quickshell
import Quickshell.Io
import "../"

// macOS-style desktop icons: whatever is in the Desktop folder, laid out in columns from the top right.
// Click selects, double click opens; the rubber band is driven by the wallpaper's mouse area.
Item {
    id: root

    // geometry (pt): icon 64, cell 96 x 104, 12 from the right edge, below the menu bar
    readonly property int iconSize: 64
    readonly property int cellW: 96
    readonly property int cellH: 104
    readonly property int marginTop: 36
    readonly property int marginSide: 12
    readonly property int rows: Math.max(1, Math.floor((height - marginTop) / cellH))

    property var items: []
    property var selected: ({})     // path -> true
    property string lastJson: ""
    property var saved: ({})        // path -> [column from the right, row]
    property var placed: []         // [{c, r}] per item, same order as items
    property bool dragging: false
    property real dragDx: 0
    property real dragDy: 0
    signal itemMenu(real x, real y, var paths)

    readonly property int maxCols: Math.max(1, Math.floor((width - marginSide) / cellW))
    function cellX(c) { return width - marginSide - cellW * (c + 1); }
    function cellY(r) { return marginTop + r * cellH; }

    function recompute() {
        if (width <= 0) return;
        const occ = ({}), out = new Array(items.length);
        for (let i = 0; i < items.length; i++) {
            const p = saved[items[i].path];
            if (p && p[0] < maxCols && p[1] < rows && !occ[p[0] + "," + p[1]]) {
                out[i] = { c: p[0], r: p[1] };
                occ[p[0] + "," + p[1]] = true;
            }
        }
        for (let i = 0; i < items.length; i++) {
            if (out[i]) continue;
            let done = false;
            for (let c = 0; c < maxCols && !done; c++)
                for (let r = 0; r < rows && !done; r++)
                    if (!occ[c + "," + r]) { out[i] = { c: c, r: r }; occ[c + "," + r] = true; done = true; }
            if (!done) out[i] = { c: 0, r: 0 };
        }
        placed = out;
    }
    onItemsChanged: recompute()
    onSavedChanged: recompute()
    onRowsChanged: recompute()
    onWidthChanged: recompute()

    // nearest free cell to (c, r), not in occ
    function nearestFree(c, r, occ) {
        let best = null, bd = 1e9;
        for (let cc = 0; cc < maxCols; cc++)
            for (let rr = 0; rr < rows; rr++) {
                if (occ[cc + "," + rr]) continue;
                const d = (cc - c) * (cc - c) + (rr - r) * (rr - r);
                if (d < bd) { bd = d; best = { c: cc, r: rr }; }
            }
        return best || { c: c, r: r };
    }
    function drop() {
        const occ = ({}), next = ({});
        const moving = [];
        for (let i = 0; i < items.length; i++) {
            const pl = placed[i];
            if (isSelected(items[i].path)) {
                const x = cellX(pl.c) + dragDx, y = cellY(pl.r) + dragDy;
                moving.push({ i: i,
                    c: Math.max(0, Math.min(maxCols - 1, Math.round((width - marginSide - cellW - x) / cellW))),
                    r: Math.max(0, Math.min(rows - 1, Math.round((y - marginTop) / cellH))) });
            } else { occ[pl.c + "," + pl.r] = true; next[items[i].path] = [pl.c, pl.r]; }
        }
        for (const m of moving) {
            const f = occ[m.c + "," + m.r] ? nearestFree(m.c, m.r, occ) : { c: m.c, r: m.r };
            occ[f.c + "," + f.r] = true;
            next[items[m.i].path] = [f.c, f.r];
        }
        dragging = false;
        dragDx = 0; dragDy = 0;
        saved = next;
        store.setText(JSON.stringify(next));
    }
    // Clean Up: forget every saved spot, icons go back to the tidy grid
    function cleanUp() { saved = ({}); store.setText("{}"); }

    FileView {
        id: store
        path: Quickshell.env("HOME") + "/.config/ishell/desktop-positions.json"
        onLoaded: { try { root.saved = JSON.parse(store.text()); } catch (e) {} }
    }

    function isSelected(path) { return selected[path] === true; }
    function clearSelection() { if (Object.keys(selected).length) selected = ({}); }
    function select(path, additive) {
        const s = additive ? Object.assign({}, selected) : ({});
        if (additive && s[path]) delete s[path]; else s[path] = true;
        selected = s;
    }
    // rubber band: select every icon whose box meets the rectangle
    function selectRect(x1, y1, x2, y2, additive) {
        const s = additive ? Object.assign({}, selected) : ({});
        for (let i = 0; i < grid.count; i++) {
            const c = grid.itemAt(i);
            if (!c) continue;
            const l = c.x + (cellW - iconSize) / 2, t = c.y;
            const r = l + iconSize, b = c.y + iconSize + 22;
            if (r >= Math.min(x1, x2) && l <= Math.max(x1, x2) && b >= Math.min(y1, y2) && t <= Math.max(y1, y2))
                s[items[i].path] = true;
        }
        selected = s;
    }
    function open(it) {
        if (it.kind === "dir") Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-finder"), it.path]);
        else if (it.kind === "app") Quickshell.execDetached(["gio", "launch", it.path]);
        else Quickshell.execDetached(["xdg-open", it.path]);
    }

    function iconFor(it) {
        if (it.kind === "dir") return Qt.resolvedUrl("../assets/desktop/folder.svg");
        if (it.kind === "image") return "file://" + it.path;
        if (it.kind === "app" && it.icon !== "") {
            if (it.icon.charAt(0) === "/") return "file://" + it.icon;
            return Quickshell.iconPath(it.icon, "application-x-executable");
        }
        return Quickshell.iconPath("text-x-generic", true);
    }

    Process {
        id: lister
        command: ["python3", Quickshell.shellPath("scripts/desktop-items.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root.lastJson || text === "") return;
                root.lastJson = text;
                try { root.items = JSON.parse(text); } catch (e) {}
                // drop selections of items that vanished
                const keep = ({});
                for (const it of root.items) if (root.selected[it.path]) keep[it.path] = true;
                root.selected = keep;
            }
        }
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: lister.running = true }

    Repeater {
        id: grid
        model: root.items
        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool sel: root.isSelected(modelData.path)
            width: root.cellW
            height: root.cellH
            readonly property var pl: root.placed[index] || { c: 0, r: 0 }
            readonly property bool moving: root.dragging && sel
            x: root.cellX(pl.c) + (moving ? root.dragDx : 0)
            y: root.cellY(pl.r) + (moving ? root.dragDy : 0)
            z: moving ? 10 : 0
            opacity: moving ? 0.85 : 1
            Behavior on x { enabled: !root.dragging; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }
            Behavior on y { enabled: !root.dragging; NumberAnimation { duration: 170; easing.type: Easing.OutCubic } }

            Rectangle {
                id: iconBg
                width: root.iconSize + 8; height: root.iconSize + 8
                x: (root.cellW - width) / 2; y: 0
                radius: 10
                color: cell.sel ? Qt.rgba(1, 1, 1, 0.22) : "transparent"
            }
            Image {
                id: pic
                width: root.iconSize; height: root.iconSize
                x: (root.cellW - width) / 2; y: 4
                source: root.iconFor(cell.modelData)
                sourceSize.width: root.iconSize * 2
                sourceSize.height: root.iconSize * 2
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                mipmap: true
            }
            // label: white 11pt with a soft shadow; selected = blue pill
            Rectangle {
                id: pill
                anchors.horizontalCenter: parent.horizontalCenter
                y: root.iconSize + 10
                width: Math.min(root.cellW - 4, lbl.implicitWidth + 10)
                height: lbl.implicitHeight + 2
                radius: 4
                color: cell.sel ? Theme.blue : "transparent"
                Text {
                    id: lbl
                    anchors.centerIn: parent
                    width: root.cellW - 14
                    text: cell.modelData.label
                    color: "white"
                    font.family: Theme.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Medium
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.Wrap
                    maximumLineCount: cell.sel ? 4 : 2
                    elide: Text.ElideRight
                    style: cell.sel ? Text.Normal : Text.Outline
                    styleColor: Qt.rgba(0, 0, 0, 0.55)
                }
            }
            MouseArea {
                id: ma
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                property real sx: 0
                property real sy: 0
                onPressed: mouse => {
                    const p = mapToItem(root, mouse.x, mouse.y);
                    sx = p.x; sy = p.y;
                    if (mouse.button === Qt.RightButton) {
                        if (!root.isSelected(cell.modelData.path)) root.select(cell.modelData.path, false);
                        root.itemMenu(p.x, p.y, Object.keys(root.selected));
                        return;
                    }
                    const add = (mouse.modifiers & Qt.ControlModifier) || (mouse.modifiers & Qt.ShiftModifier);
                    if (!root.isSelected(cell.modelData.path) || add) root.select(cell.modelData.path, add);
                }
                onPositionChanged: mouse => {
                    if (!(pressedButtons & Qt.LeftButton)) return;
                    const p = mapToItem(root, mouse.x, mouse.y);
                    if (!root.dragging && Math.hypot(p.x - sx, p.y - sy) < 6) return;
                    root.dragging = true;
                    root.dragDx = p.x - sx;
                    root.dragDy = p.y - sy;
                }
                onReleased: mouse => { if (root.dragging) root.drop(); }
                onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) root.open(cell.modelData); }
            }
        }
    }
}
