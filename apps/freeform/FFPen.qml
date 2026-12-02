pragma Singleton
import QtQuick

// Pen kinds of Freeform's drawing menu (Pen, Monoline, Marker, Pencil, Crayon, Fountain Pen, Reed, Watercolor) painted on a Canvas 2D context.
QtObject {
    readonly property var kinds: ["Pen", "Monoline", "Marker", "Pencil", "Crayon", "Fountain Pen", "Reed", "Watercolor"]
    readonly property var widths: [2, 4, 7, 12, 18]
    function parse(s) {
        const out = [];
        if (!s) return out;
        for (const p of s.split(" ")) { const q = p.split(","); out.push([parseFloat(q[0]), parseFloat(q[1])]); }
        return out;
    }
    function paint(c, pts, tool, color, lw, w, h) {
        const p = parse(pts);
        if (!p.length) return;
        const X = i => p[i][0] * w, Y = i => p[i][1] * h;
        c.strokeStyle = color; c.fillStyle = color; c.lineJoin = "round"; c.lineCap = "round";
        const path = () => {
            c.beginPath(); c.moveTo(X(0), Y(0));
            if (p.length === 1) c.lineTo(X(0) + 0.01, Y(0));
            for (let i = 1; i < p.length - 1; i++) c.quadraticCurveTo(X(i), Y(i), (X(i) + X(i + 1)) / 2, (Y(i) + Y(i + 1)) / 2);
            if (p.length > 1) c.lineTo(X(p.length - 1), Y(p.length - 1));
        };
        switch (tool) {
        case "Monoline": c.lineWidth = Math.max(1, lw * 0.8); path(); c.stroke(); break;
        case "Marker": c.globalAlpha = 0.72; c.lineWidth = lw * 1.8; c.lineCap = "butt"; path(); c.stroke(); c.globalAlpha = 1; break;
        case "Pencil": c.globalAlpha = 0.8; c.lineWidth = Math.max(1, lw * 0.7); path(); c.stroke(); c.globalAlpha = 0.35; c.lineWidth = Math.max(1, lw * 1.2); path(); c.stroke(); c.globalAlpha = 1; break;
        case "Crayon": for (let k = 0; k < 3; k++) { c.globalAlpha = 0.5; c.lineWidth = lw * (1.5 - k * 0.3); c.setLineDash([lw * (0.8 + k * 0.5), lw * 0.35]); c.save(); c.translate(k * 0.6 - 0.6, k * 0.4 - 0.4); path(); c.stroke(); c.restore(); } c.setLineDash([]); c.globalAlpha = 1; break;
        case "Fountain Pen":
            for (let i = 1; i < p.length; i++) {
                const d = Math.hypot(X(i) - X(i - 1), Y(i) - Y(i - 1));
                c.lineWidth = Math.max(lw * 0.35, lw * 1.25 - d * 0.12); c.beginPath(); c.moveTo(X(i - 1), Y(i - 1)); c.lineTo(X(i), Y(i)); c.stroke();
            }
            if (p.length === 1) { c.lineWidth = lw; path(); c.stroke(); }
            break;
        case "Reed": c.lineCap = "butt"; c.lineWidth = lw * 1.4;
            for (let i = 1; i < p.length; i++) { c.beginPath(); c.moveTo(X(i - 1) - lw * 0.5, Y(i - 1) + lw * 0.5); c.lineTo(X(i - 1) + lw * 0.5, Y(i - 1) - lw * 0.5); c.lineTo(X(i) + lw * 0.5, Y(i) - lw * 0.5); c.lineTo(X(i) - lw * 0.5, Y(i) + lw * 0.5); c.closePath(); c.fill(); }
            break;
        case "Watercolor": c.globalAlpha = 0.22; for (let k = 0; k < 3; k++) { c.lineWidth = lw * (2.6 - k * 0.6); path(); c.stroke(); } c.globalAlpha = 1; break;
        default: c.lineWidth = lw; path(); c.stroke();     // Pen
        }
    }
}
