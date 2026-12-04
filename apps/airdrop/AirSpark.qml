import QtQuick

// Four-point sparkle (the little stars on the AirDrop glyph and on the selected sidebar row of the reference).
Canvas {
    id: s
    property real size: 8
    property color color: "#ffffff"
    width: size; height: size
    antialiasing: true
    onColorChanged: requestPaint()
    onSizeChanged: requestPaint()
    onPaint: {
        const ctx = getContext("2d"); ctx.reset();
        const c = width / 2, k = width * 0.12;
        ctx.beginPath(); ctx.moveTo(c, 0);
        ctx.quadraticCurveTo(c + k, c - k, width, c);
        ctx.quadraticCurveTo(c + k, c + k, c, height);
        ctx.quadraticCurveTo(c - k, c + k, 0, c);
        ctx.quadraticCurveTo(c - k, c - k, c, 0);
        ctx.closePath(); ctx.fillStyle = s.color; ctx.fill();
    }
}
