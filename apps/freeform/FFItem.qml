import QtQuick
import "../mac"
import "."

// One item of a board (shape, sticky note, text box, pen stroke, picture, connector line, frame). The board owns the data (ListModel);
// this only paints it and hosts the inline text editor.
Item {
    id: it
    required property var model
    required property int index
    property var board
    readonly property string t: model.t
    readonly property bool isLine: t === "line"
    readonly property real pad: 12
    x: isLine ? Math.min(model.px, model.ex) - pad : model.px
    y: isLine ? Math.min(model.py, model.ey) - pad : model.py
    width: isLine ? Math.abs(model.ex - model.px) + 2 * pad : Math.max(1, model.pw)
    height: isLine ? Math.abs(model.ey - model.py) + 2 * pad : Math.max(1, model.ph)
    rotation: isLine ? 0 : model.rot
    opacity: model.opa
    readonly property bool editing: board && board.editIid === model.iid
    readonly property real rs: Math.max(1, Math.min(4, Math.ceil((board ? board.zoom : 1) - 0.001)))   // canvases render at the zoom so they stay sharp
    readonly property bool boxy: t === "shape" || t === "sticky" || t === "frame"

    // ---- sticky shadow + body
    MacShadow { visible: it.t === "sticky"; radius: 2; spread: 9; offsetY: 4; strength: 0.22 }
    Rectangle { visible: it.t === "sticky"; anchors.fill: parent; color: it.model.fill; radius: 2 }

    // ---- shapes / frames
    Canvas {
        id: shapeCv
        width: it.width * it.rs; height: it.height * it.rs; scale: 1 / it.rs; transformOrigin: Item.TopLeft
        visible: it.t === "shape" || it.t === "frame"
        renderTarget: Canvas.Image
        readonly property string sig: it.model.fill + "|" + it.model.stk + "|" + it.model.lw + "|" + it.model.kind + "|" + it.model.dash + "|" + it.rs
        onSigChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"), W = width / it.rs, H = height / it.rs;
            c.clearRect(0, 0, width, height); c.scale(it.rs, it.rs);
            const lw = it.model.lw, k = it.t === "frame" ? "roundrect" : it.model.kind;
            c.save(); c.translate(lw / 2, lw / 2);
            FFShapes.trace(c, k, Math.max(1, W - lw), Math.max(1, H - lw));
            if (it.model.fill !== "" && it.model.fill !== "none") { c.fillStyle = it.model.fill; c.fill(); }
            if (lw > 0 && it.model.stk !== "" && it.model.stk !== "none") {
                c.strokeStyle = it.model.stk; c.lineWidth = lw; c.lineJoin = "round";
                c.setLineDash(it.model.dash ? [lw * 3, lw * 2] : []);
                c.stroke();
            }
            c.restore();
        }
    }

    // ---- pen strokes: points are stored 0..1 inside the item's box so the stroke scales with it
    Canvas {
        id: strokeCv
        readonly property real padw: Math.ceil(it.model.lw * 2.5 + 4)
        x: -padw; y: -padw; width: (it.width + 2 * padw) * it.rs; height: (it.height + 2 * padw) * it.rs; scale: 1 / it.rs; transformOrigin: Item.TopLeft
        visible: it.t === "stroke"
        renderTarget: Canvas.Image
        readonly property string sig: it.model.pts + "|" + it.model.stk + "|" + it.model.lw + "|" + it.model.tool + "|" + it.rs
        onSigChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height);
            if (it.t !== "stroke") return;
            c.scale(it.rs, it.rs); c.translate(padw, padw);
            FFPen.paint(c, it.model.pts, it.model.tool, it.model.stk, it.model.lw, it.width, it.height);
        }
    }

    // ---- connector lines
    Canvas {
        id: lineCv
        width: it.width * it.rs; height: it.height * it.rs; scale: 1 / it.rs; transformOrigin: Item.TopLeft
        visible: it.isLine
        renderTarget: Canvas.Image
        readonly property string sig: it.model.px + "," + it.model.py + "," + it.model.ex + "," + it.model.ey + it.model.stk + it.model.lw + it.model.arrow + it.model.dash + it.model.kind + "|" + it.rs
        onSigChanged: requestPaint()
        onPaint: {
            const c = getContext("2d");
            c.clearRect(0, 0, width, height); c.scale(it.rs, it.rs);
            if (!it.isLine) return;
            const ox = Math.min(it.model.px, it.model.ex) - it.pad, oy = Math.min(it.model.py, it.model.ey) - it.pad;
            const ax = it.model.px - ox, ay = it.model.py - oy, bx = it.model.ex - ox, by = it.model.ey - oy, lw = it.model.lw;
            c.strokeStyle = it.model.stk; c.fillStyle = it.model.stk; c.lineWidth = lw; c.lineCap = "round"; c.lineJoin = "round";
            c.setLineDash(it.model.dash ? [lw * 3, lw * 2] : []);
            c.beginPath(); c.moveTo(ax, ay);
            if (it.model.kind === "curve") { const mx = (ax + bx) / 2, my = (ay + by) / 2; c.bezierCurveTo(mx, ay, mx, by, bx, by); }
            else if (it.model.kind === "elbow") { c.lineTo((ax + bx) / 2, ay); c.lineTo((ax + bx) / 2, by); c.lineTo(bx, by); }
            else c.lineTo(bx, by);
            c.stroke();
            c.setLineDash([]);
            if (it.model.arrow > 0) {     // arrow head at the end (1) and also at the start (2)
                const head = (x, y, px, py) => {
                    const a = Math.atan2(y - py, x - px), s = 8 + lw * 1.5;
                    c.beginPath(); c.moveTo(x, y); c.lineTo(x - s * Math.cos(a - 0.45), y - s * Math.sin(a - 0.45));
                    c.lineTo(x - s * Math.cos(a + 0.45), y - s * Math.sin(a + 0.45)); c.closePath(); c.fill();
                };
                const ex2 = it.model.kind === "elbow" ? (ax + bx) / 2 : (it.model.kind === "curve" ? (ax + bx) / 2 : ax);
                const ey2 = it.model.kind === "elbow" ? by : (it.model.kind === "curve" ? by : ay);
                head(bx, by, ex2, ey2);
                if (it.model.arrow > 1) head(ax, ay, it.model.kind === "elbow" ? (ax + bx) / 2 : (it.model.kind === "curve" ? (ax + bx) / 2 : bx), it.model.kind === "elbow" || it.model.kind === "curve" ? ay : by);
            }
        }
    }

    // ---- pictures
    Image {
        id: img
        anchors.fill: parent
        visible: it.t === "image"
        source: it.t === "image" && it.model.src !== "" ? "file://" + it.model.src.split("/").map(encodeURIComponent).join("/") : ""
        fillMode: Image.Stretch; asynchronous: true; smooth: true; mipmap: true
        sourceSize: Qt.size(1800, 1800)
        onStatusChanged: if (status === Image.Ready && it.model.ar === 0 && implicitHeight > 0 && it.board) it.board.fitImage(it.model.iid, implicitWidth / implicitHeight)
        Rectangle { anchors.fill: parent; visible: img.status === Image.Loading; color: MacStyle.field
            SequentialAnimation on opacity { running: parent.visible; loops: Animation.Infinite; NumberAnimation { to: 0.4; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
    }

    // ---- tables: kind "RxC", cell texts as a JSON array in txt
    Canvas {
        id: tableCv
        width: it.width * it.rs; height: it.height * it.rs; scale: 1 / it.rs; transformOrigin: Item.TopLeft
        visible: it.t === "table"
        renderTarget: Canvas.Image
        readonly property string sig: it.model.kind + "|" + it.model.stk + "|" + it.model.lw + "|" + it.model.fill + "|" + it.rs
        onSigChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"); c.clearRect(0, 0, width, height); c.scale(it.rs, it.rs);
            if (it.t !== "table") return;
            const W = it.width, H = it.height;
            const rc = it.model.kind.split("x").map(Number), R = rc[0], C = rc[1];
            c.fillStyle = it.model.fill; c.fillRect(0, 0, W, H);
            c.strokeStyle = it.model.stk; c.lineWidth = Math.max(1, it.model.lw);
            c.strokeRect(0.5, 0.5, W - 1, H - 1);
            c.beginPath();
            for (let r = 1; r < R; r++) { c.moveTo(0, r * H / R); c.lineTo(W, r * H / R); }
            for (let k = 1; k < C; k++) { c.moveTo(k * W / C, 0); c.lineTo(k * W / C, H); }
            c.stroke();
        }
    }
    Repeater {
        model: it.t === "table" ? it.model.kind.split("x").map(Number).reduce((a, b) => a * b, 1) : 0
        Item {
            required property int index
            readonly property int nC: it.model.kind.split("x").map(Number)[1]
            readonly property int nR: it.model.kind.split("x").map(Number)[0]
            readonly property var cells: { try { return JSON.parse(it.model.txt); } catch (e) { return []; } }
            readonly property bool editingCell: it.board && it.board.cellIid === it.model.iid && it.board.cellIdx === index
            x: (index % nC) * it.width / nC; y: Math.floor(index / nC) * it.height / nR; width: it.width / nC; height: it.height / nR
            Text { visible: !parent.editingCell; anchors { fill: parent; margins: 6 } verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; text: parent.cells[index] || ""; color: it.model.tcol; font.family: MacStyle.font; font.pixelSize: it.model.fs; font.bold: it.model.bold; font.italic: it.model.ital }
            TextInput {
                visible: parent.editingCell; anchors { fill: parent; margins: 6 } verticalAlignment: TextInput.AlignVCenter; text: parent.cells[index] || ""
                color: it.model.tcol; font.family: MacStyle.font; font.pixelSize: it.model.fs; selectionColor: MacStyle.accent
                onVisibleChanged: if (visible) { forceActiveFocus(); selectAll(); }
                onTextEdited: { const c = parent.cells.slice(); while (c.length < parent.nR * parent.nC) c.push(""); c[index] = text; it.board.setProp(it.model.iid, "txt", JSON.stringify(c), false); }
                onAccepted: { const n = (index + 1) % (parent.nR * parent.nC); it.board.cellIdx = n; }
                Keys.onEscapePressed: it.board.endCell()
                Keys.onTabPressed: { it.board.cellIdx = (index + 1) % (parent.nR * parent.nC); }
            }
        }
    }

    // ---- frame title
    Text {
        visible: it.t === "frame"
        x: 6; y: -22; width: parent.width - 12; elide: Text.ElideRight
        text: it.model.txt !== "" ? it.model.txt : "Frame"; color: MacStyle.dim
        font.family: MacStyle.font; font.pixelSize: 13; font.weight: Font.DemiBold
    }

    // ---- text (text boxes, sticky notes and text inside shapes)
    TextEdit {
        id: ed
        visible: it.t === "text" || it.t === "sticky" || it.t === "shape"
        x: it.t === "text" ? 4 : 10; y: it.t === "text" ? 4 : 0
        width: parent.width - 2 * x
        height: it.t === "text" ? implicitHeight : parent.height
        verticalAlignment: it.t === "text" ? TextEdit.AlignTop : TextEdit.AlignVCenter
        horizontalAlignment: it.model.al === 1 ? TextEdit.AlignHCenter : it.model.al === 2 ? TextEdit.AlignRight : (it.t === "text" ? TextEdit.AlignLeft : TextEdit.AlignHCenter)
        wrapMode: TextEdit.Wrap
        color: it.model.tcol
        font.family: MacStyle.font; font.pixelSize: it.model.fs; font.bold: it.model.bold; font.italic: it.model.ital
        selectionColor: MacStyle.accent; selectedTextColor: "white"
        readOnly: !it.editing
        activeFocusOnPress: false
        selectByMouse: true
        textFormat: TextEdit.PlainText
        property string stored: it.model.txt
        onStoredChanged: if (text !== stored) text = stored
        Component.onCompleted: text = it.model.txt
        onTextChanged: if (it.editing && it.board && text !== it.model.txt) it.board.setProp(it.model.iid, "txt", text, false)
        onContentHeightChanged: if (it.t === "text" && it.board && Math.abs(it.model.ph - (contentHeight + 8)) > 0.5) it.board.setProp(it.model.iid, "ph", Math.max(28, contentHeight + 8), false)
        Keys.onEscapePressed: if (it.board) it.board.endEdit()
        Text { visible: it.editing && ed.text === "" && it.t !== "sticky"; text: it.t === "text" ? "Text" : ""; color: MacStyle.iconDim; font: ed.font; x: 0; y: 0 }
    }
    Connections {
        target: it.board
        function onEditIidChanged() {
            if (it.board.editIid === it.model.iid) { ed.forceActiveFocus(); ed.selectAll(); }
            else if (ed.activeFocus) ed.focus = false;
        }
    }
}
