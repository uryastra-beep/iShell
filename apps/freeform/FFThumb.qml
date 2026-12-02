import QtQuick

// Board thumbnail (list / gallery): the board's items drawn as tiny coloured blocks, fitted into the box.
Canvas {
    id: c
    property var items: []
    renderTarget: Canvas.Image
    onItemsChanged: requestPaint()
    onWidthChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.clearRect(0, 0, width, height);
        const l = items || [];
        if (!l.length) return;
        let x0 = 1e9, y0 = 1e9, x1 = -1e9, y1 = -1e9;
        for (const i of l) {
            const ax = i.x, ay = i.y, bx = i.t === "l" ? i.x2 : i.x + i.w, by = i.t === "l" ? i.y2 : i.y + i.h;
            x0 = Math.min(x0, ax, bx); y0 = Math.min(y0, ay, by); x1 = Math.max(x1, ax, bx); y1 = Math.max(y1, ay, by);
        }
        const pad = 5, s = Math.min((width - 2 * pad) / Math.max(1, x1 - x0), (height - 2 * pad) / Math.max(1, y1 - y0), 1);
        const ox = (width - (x1 - x0) * s) / 2 - x0 * s, oy = (height - (y1 - y0) * s) / 2 - y0 * s;
        for (const i of l) {
            g.fillStyle = i.c; g.strokeStyle = i.c;
            if (i.t === "l") { g.lineWidth = 1; g.beginPath(); g.moveTo(i.x * s + ox, i.y * s + oy); g.lineTo(i.x2 * s + ox, i.y2 * s + oy); g.stroke(); }
            else if (i.t === "s") { g.globalAlpha = 0.8; g.fillRect(i.x * s + ox, i.y * s + oy, Math.max(1, i.w * s), Math.max(1, i.h * s) * 0.15 + 1); g.globalAlpha = 1; }
            else if (i.k === "ellipse") { g.beginPath(); g.ellipse(i.x * s + ox, i.y * s + oy, i.w * s, i.h * s); g.fill(); }
            else g.fillRect(i.x * s + ox, i.y * s + oy, Math.max(2, i.w * s), Math.max(2, i.h * s));
        }
    }
}
