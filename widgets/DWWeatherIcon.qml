import QtQuick

// The weather glyphs of desk-widgets' Weather card (sun, moon, cloud, rain, snow, fog, bolt), drawn on a canvas.
// Centered in a square of `s` pixels; code = WMO weather code as Open-Meteo reports it.
Canvas {
    id: ic
    property int code: 0
    property bool isDay: true
    property real s: 22
    width: s; height: s
    onCodeChanged: requestPaint()
    onIsDayChanged: requestPaint()
    onSChanged: requestPaint()
    onPaint: {
        const g = getContext("2d");
        g.reset();
        const cx = s / 2, cy = s / 2;
        const SUN = "#ffd60a", RAIN = "#8ccbff";
        const cloudC = isDay ? "#ffffff" : "#d5dbe8";
        function circle(x, y, r, col) { g.fillStyle = col; g.beginPath(); g.arc(x, y, r, 0, Math.PI * 2); g.fill(); }
        function sun(x, y, z) {
            circle(x, y, z * 0.22, SUN);
            g.strokeStyle = SUN; g.lineWidth = Math.max(1, z * 0.08); g.lineCap = "round";
            for (let k = 0; k < 8; k++) {
                const a = k * Math.PI / 4, dx = Math.cos(a), dy = Math.sin(a);
                g.beginPath(); g.moveTo(x + dx * z * 0.33, y + dy * z * 0.33); g.lineTo(x + dx * z * 0.46, y + dy * z * 0.46); g.stroke();
            }
        }
        function moon(x, y, z) {
            const r = z * 0.42;
            g.save();
            g.beginPath(); g.arc(x, y, r, 0, Math.PI * 2); g.clip();
            g.fillStyle = "#f2f2f7"; g.fillRect(x - r, y - r, r * 2, r * 2);
            g.globalCompositeOperation = "destination-out";
            g.beginPath(); g.arc(x - r * 0.35 + r, y - r * 1.25 + r, r, 0, Math.PI * 2); g.fill();
            g.restore();
        }
        function cloud(col, x, y, z) {
            g.fillStyle = col;
            function el(ex, ey, ew, eh) { g.beginPath(); g.ellipse(ex, ey, ew, eh); g.fill(); }
            el(x - z * 0.48, y - z * 0.08, z * 0.42, z * 0.36);
            el(x - z * 0.24, y - z * 0.32, z * 0.5, z * 0.5);
            el(x + z * 0.08, y - z * 0.12, z * 0.4, z * 0.4);
            g.beginPath(); g.roundedRect(x - z * 0.46, y + z * 0.02, z * 0.92, z * 0.26, z * 0.13, z * 0.13); g.fill();
        }
        if (code === 0) { if (isDay) sun(cx, cy, s); else moon(cx, cy, s * 0.9); return; }
        if (code === 1 || code === 2) {
            if (isDay) sun(cx - s * 0.18, cy - s * 0.16, s * 0.7); else moon(cx - s * 0.16, cy - s * 0.16, s * 0.6);
            cloud(cloudC, cx + s * 0.08, cy + s * 0.12, s * 0.78);
            return;
        }
        const precip = code >= 51;
        cloud(cloudC, cx, precip ? cy - s * 0.14 : cy, s);
        g.lineCap = "round";
        if (code === 45 || code === 48) {
            g.strokeStyle = cloudC; g.lineWidth = Math.max(1, s * 0.08);
            for (let k = 0; k < 2; k++) { g.beginPath(); g.moveTo(cx - s * 0.4 + k * s * 0.1, cy + s * 0.3 + k * s * 0.14); g.lineTo(cx + s * 0.4 - k * s * 0.1, cy + s * 0.3 + k * s * 0.14); g.stroke(); }
        } else if ((code >= 71 && code <= 77) || code === 85 || code === 86) {
            for (let k = 0; k < 3; k++) circle(cx - s * 0.25 + k * s * 0.25, cy + s * 0.3 + (k % 2) * s * 0.1, s * 0.06, "#ffffff");
        } else if (code >= 95) {
            g.fillStyle = SUN; g.beginPath();
            g.moveTo(cx + s * 0.05, cy + s * 0.05); g.lineTo(cx - s * 0.12, cy + s * 0.34); g.lineTo(cx, cy + s * 0.34);
            g.lineTo(cx - s * 0.06, cy + s * 0.55); g.lineTo(cx + s * 0.16, cy + s * 0.24); g.lineTo(cx + s * 0.04, cy + s * 0.24);
            g.closePath(); g.fill();
        } else if (precip) {
            g.strokeStyle = RAIN; g.lineWidth = Math.max(1, s * 0.08);
            for (let k = 0; k < 3; k++) { const x = cx - s * 0.25 + k * s * 0.25; g.beginPath(); g.moveTo(x, cy + s * 0.2); g.lineTo(x - s * 0.07, cy + s * 0.42); g.stroke(); }
        }
    }
}
