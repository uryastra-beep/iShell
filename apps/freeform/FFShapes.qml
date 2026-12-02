pragma Singleton
import QtQuick

// Shape library of the Freeform replica: every shape is a path traced on a Canvas 2D context inside a w x h box.
QtObject {
    readonly property var kinds: [
        { id: "rect", label: "Rectangle" }, { id: "roundrect", label: "Rounded Rectangle" }, { id: "ellipse", label: "Circle" },
        { id: "triangle", label: "Triangle" }, { id: "rtriangle", label: "Right Triangle" }, { id: "diamond", label: "Diamond" },
        { id: "parallelogram", label: "Parallelogram" }, { id: "trapezoid", label: "Trapezoid" }, { id: "pentagon", label: "Pentagon" },
        { id: "hexagon", label: "Hexagon" }, { id: "octagon", label: "Octagon" }, { id: "star", label: "Star" },
        { id: "arrow", label: "Arrow" }, { id: "chevron", label: "Chevron" }, { id: "cross", label: "Cross" },
        { id: "bubble", label: "Speech Bubble" }, { id: "heart", label: "Heart" }
    ]
    function poly(c, w, h, p) {
        c.moveTo(p[0] * w, p[1] * h);
        for (let i = 2; i < p.length; i += 2) c.lineTo(p[i] * w, p[i + 1] * h);
        c.closePath();
    }
    function ngon(c, w, h, n, rot) {
        for (let i = 0; i < n; i++) {
            const a = rot + i * 2 * Math.PI / n, x = w / 2 + Math.cos(a) * w / 2, y = h / 2 + Math.sin(a) * h / 2;
            if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
        }
        c.closePath();
    }
    function rr(c, x, y, w, h, r) {
        r = Math.min(r, w / 2, h / 2);
        c.moveTo(x + r, y); c.lineTo(x + w - r, y); c.arcTo(x + w, y, x + w, y + r, r);
        c.lineTo(x + w, y + h - r); c.arcTo(x + w, y + h, x + w - r, y + h, r);
        c.lineTo(x + r, y + h); c.arcTo(x, y + h, x, y + h - r, r);
        c.lineTo(x, y + r); c.arcTo(x, y, x + r, y, r); c.closePath();
    }
    function trace(c, k, w, h) {
        c.beginPath();
        switch (k) {
        case "roundrect": rr(c, 0, 0, w, h, Math.min(w, h) * 0.22); break;
        case "ellipse": c.ellipse(0, 0, w, h); break;
        case "triangle": poly(c, w, h, [0.5, 0, 1, 1, 0, 1]); break;
        case "rtriangle": poly(c, w, h, [0, 0, 1, 1, 0, 1]); break;
        case "diamond": poly(c, w, h, [0.5, 0, 1, 0.5, 0.5, 1, 0, 0.5]); break;
        case "parallelogram": poly(c, w, h, [0.22, 0, 1, 0, 0.78, 1, 0, 1]); break;
        case "trapezoid": poly(c, w, h, [0.2, 0, 0.8, 0, 1, 1, 0, 1]); break;
        case "pentagon": ngon(c, w, h, 5, -Math.PI / 2); break;
        case "hexagon": ngon(c, w, h, 6, 0); break;
        case "octagon": ngon(c, w, h, 8, Math.PI / 8); break;
        case "star": {
            for (let i = 0; i < 10; i++) {
                const a = -Math.PI / 2 + i * Math.PI / 5, r = i % 2 === 0 ? 0.5 : 0.21;
                const x = w / 2 + Math.cos(a) * w * r * 1.0, y = h / 2 + Math.sin(a) * h * r * 1.0;
                if (i === 0) c.moveTo(x, y); else c.lineTo(x, y);
            }
            c.closePath(); break; }
        case "arrow": poly(c, w, h, [0, 0.3, 0.6, 0.3, 0.6, 0, 1, 0.5, 0.6, 1, 0.6, 0.7, 0, 0.7]); break;
        case "chevron": poly(c, w, h, [0, 0, 0.7, 0, 1, 0.5, 0.7, 1, 0, 1, 0.3, 0.5]); break;
        case "cross": poly(c, w, h, [0.35, 0, 0.65, 0, 0.65, 0.35, 1, 0.35, 1, 0.65, 0.65, 0.65, 0.65, 1, 0.35, 1, 0.35, 0.65, 0, 0.65, 0, 0.35, 0.35, 0.35]); break;
        case "bubble":
            c.ellipse(0, 0, w, h * 0.86);
            c.moveTo(w * 0.18, h * 0.72); c.lineTo(w * 0.1, h); c.lineTo(w * 0.42, h * 0.84); c.closePath(); break;
        case "heart":
            c.moveTo(w / 2, h);
            c.bezierCurveTo(-w * 0.1, h * 0.55, w * 0.05, -h * 0.05, w / 2, h * 0.3);
            c.bezierCurveTo(w * 0.95, -h * 0.05, w * 1.1, h * 0.55, w / 2, h); c.closePath(); break;
        default: c.rect(0, 0, w, h);
        }
    }
    // point inside the shape's box (used for hit testing: ellipse / diamond / triangle are not full boxes)
    function inside(k, u, v) {
        switch (k) {
        case "ellipse": case "bubble": return (u - 0.5) * (u - 0.5) + (v - 0.5) * (v - 0.5) <= 0.25;
        case "diamond": return Math.abs(u - 0.5) + Math.abs(v - 0.5) <= 0.5;
        case "triangle": return v >= 0 && Math.abs(u - 0.5) <= v * 0.5;
        case "rtriangle": return u <= v;
        default: return true;
        }
    }
}
