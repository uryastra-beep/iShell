import QtQuick

// Five-point star, filled (priority on) or outlined.
Canvas {
    id: s
    property bool filled: false
    property color color: "#ffb340"
    width: 17; height: 17
    antialiasing: true
    onFilledChanged: requestPaint()
    onColorChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d"); ctx.reset();
        const cx = width / 2, cy = height / 2 + 0.6, R = width / 2 - 1, r = R * 0.42;
        ctx.beginPath();
        for (let i = 0; i < 10; i++) {
            const a = -Math.PI / 2 + i * Math.PI / 5, rr = i % 2 === 0 ? R : r;
            const x = cx + Math.cos(a) * rr, y = cy + Math.sin(a) * rr;
            if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
        }
        ctx.closePath();
        ctx.lineJoin = "round"; ctx.lineWidth = 1.4; ctx.strokeStyle = s.color; ctx.stroke();
        if (s.filled) { ctx.fillStyle = s.color; ctx.fill(); }
    }
}
