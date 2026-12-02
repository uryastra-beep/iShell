import QtQuick

// Face ID unlock card (layout "faceu"), rebuilt frame by frame from a real iPhone screen recording (60 fps).
// One time base `u` (ms since the success event) drives everything, timings measured from the recording:
//   glyph / verify   blue Face ID glyph fades in (170 ms) and holds
//   unlocked         u=0..100   features fade out, corners glow
//                    u=0..210   brackets grow into a rounded square, then a circle, gaps in the ring close
//                    u=40..370  colour blue -> cyan -> teal -> green
//                    u=100..250 ring does a quick 3D nod (ellipse + trailing ghost) and settles flat
//                    u=400      a dot appears left of centre, u=440..670 it draws the check (almost linear)
//   fail             glyph fades out in 100 ms (what the recording does when Face ID does not match)
Item {
    id: fu
    property string phase: "none"          // glyph | unlocked | fail | none (set by the lock)
    property bool on: true

    property real glyphA: 0
    property real u: 0

    width: 100; height: 100

    NumberAnimation { id: fadeIn; target: fu; property: "glyphA"; to: 1; duration: 170; easing.type: Easing.OutQuad }
    SequentialAnimation {
        id: failAnim
        PauseAnimation { duration: 60 }
        NumberAnimation { target: fu; property: "glyphA"; to: 0; duration: 100; easing.type: Easing.InQuad }
    }
    NumberAnimation { id: success; target: fu; property: "u"; from: 0; to: 900; duration: 900 }

    function applyPhase() {
        fadeIn.stop(); failAnim.stop(); success.stop();
        if (phase === "unlocked") { glyphA = 1; success.restart(); }
        else if (phase === "fail") { failAnim.restart(); }
        else if (phase === "glyph") { u = 0; fadeIn.restart(); }
        else { glyphA = 0; u = 0; }
    }
    onPhaseChanged: applyPhase()
    onOnChanged: if (!on) { fadeIn.stop(); failAnim.stop(); success.stop(); glyphA = 0; u = 0; } else applyPhase()
    onGlyphAChanged: art.requestPaint()
    onUChanged: art.requestPaint()

    Canvas {
        id: art
        width: 100; height: 100
        anchors.centerIn: parent
                antialiasing: true
        renderTarget: Canvas.FramebufferObject
        renderStrategy: Canvas.Cooperative

        // ---- helpers
        function lerp(a, b, t) { return a + (b - a) * t; }
        function sm(t, a, b) { const x = Math.min(1, Math.max(0, (t - a) / (b - a))); return x * x * (3 - 2 * x); }
        // colours measured from the recording: blue -> cyan -> teal -> green
        readonly property var stops: [[0, 10, 122, 230], [40, 11, 140, 218], [100, 13, 150, 196], [170, 25, 181, 194], [240, 44, 202, 155], [300, 55, 197, 117], [370, 56, 195, 88]]
        function colorAt(t) {
            const S = stops;
            if (t <= S[0][0]) return [S[0][1], S[0][2], S[0][3]];
            for (let i = 1; i < S.length; i++) {
                if (t <= S[i][0]) {
                    const k = (t - S[i - 1][0]) / (S[i][0] - S[i - 1][0]);
                    return [lerp(S[i - 1][1], S[i][1], k), lerp(S[i - 1][2], S[i][2], k), lerp(S[i - 1][3], S[i][3], k)];
                }
            }
            const L = S[S.length - 1]; return [L[1], L[2], L[3]];
        }
        function css(c, a) { return "rgba(" + Math.round(c[0]) + "," + Math.round(c[1]) + "," + Math.round(c[2]) + "," + a + ")"; }

        // rounded square -> circle perimeter, starting at the right-edge midpoint going clockwise
        // (h = half size, rho = corner radius; rho == h is a circle)
        function perimLen(h, rho) { return 8 * (h - rho) + 2 * Math.PI * rho; }
        function pointAt(d, h, rho) {
            const a = h - rho, q = Math.PI * rho / 2;
            const segs = [a, q, 2 * a, q, 2 * a, q, 2 * a, q, a];
            let i = 0, r = d;
            while (i < segs.length - 1 && r > segs[i]) { r -= segs[i]; i++; }
            const t = segs[i] > 0 ? r / segs[i] : 0;
            switch (i) {
            case 0: return [h, t * a];
            case 1: { const th = t * Math.PI / 2; return [a + rho * Math.cos(th), a + rho * Math.sin(th)]; }
            case 2: return [a - t * 2 * a, h];
            case 3: { const th = Math.PI / 2 + t * Math.PI / 2; return [-a + rho * Math.cos(th), a + rho * Math.sin(th)]; }
            case 4: return [-h, a - t * 2 * a];
            case 5: { const th = Math.PI + t * Math.PI / 2; return [-a + rho * Math.cos(th), -a + rho * Math.sin(th)]; }
            case 6: return [-a + t * 2 * a, -h];
            case 7: { const th = 1.5 * Math.PI + t * Math.PI / 2; return [a + rho * Math.cos(th), -a + rho * Math.sin(th)]; }
            default: return [h, -a + t * a];
            }
        }

        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const D = 76;                              // glyph box = ring diameter (as in the recording)
            const lw = D * 0.042;                      // stroke measured: ~4.4 px of 105
            const h = D / 2 - lw / 2;                  // centre-line half size
            const cx = width / 2, cy = height / 2;
            ctx.lineCap = "round"; ctx.lineJoin = "round";
            ctx.lineWidth = lw;

            const t = u;
            const col = colorAt(t);
            const featA = (1 - sm(t, 0, 100)) * glyphA;
            const ringA = glyphA;
            const glow = sm(t, 0, 70) * (1 - sm(t, 100, 260)) + 0.12 * sm(t, 100, 200);
            const rho = lerp(0.09 * D, h, sm(t, 40, 130));
            const gap = t < 140 ? lerp(0.51, 0.15, sm(t, 0, 140)) : lerp(0.15, 0, sm(t, 140, 210));
            const tilt = Math.max(0, 0.5 * sm(t, 100, 170) - 0.5 * sm(t, 170, 250));

            function ringPath(offY, sy) {
                const q = perimLen(h, rho) / 4, gh = gap * q / 2;
                for (let k = 0; k < 4; k++) {
                    const d0 = k * q + gh, d1 = (k + 1) * q - gh;
                    if (d1 <= d0) continue;
                    ctx.beginPath();
                    const N = 36;
                    for (let i = 0; i <= N; i++) {
                        const p = pointAt(d0 + (d1 - d0) * i / N, h, rho);
                        const x = cx + p[0], y = cy + offY + p[1] * sy;
                        if (i === 0) ctx.moveTo(x, y); else ctx.lineTo(x, y);
                    }
                    ctx.stroke();
                }
            }

            // ---- trailing ghost while the ring nods
            if (tilt > 0.02 && ringA > 0.01) {
                ctx.globalAlpha = ringA * 0.34 * Math.min(1, tilt / 0.3);
                ctx.strokeStyle = css(colorAt(t - 70), 1);
                ringPath(tilt * 13, Math.cos(tilt * 1.35));
            }

            // ---- glyph corners / ring (same path: the brackets are the ring with big gaps)
            ctx.globalAlpha = ringA;
            ctx.strokeStyle = css(col, 1);
            if (glow > 0.02) { ctx.shadowColor = css(colorAt(Math.max(t, 60)), Math.min(1, glow * 0.95)); ctx.shadowBlur = 11 * glow; }
            ringPath(0, Math.cos(tilt));
            ctx.shadowBlur = 0;

            // ---- face features (eyes, nose, smile)
            if (featA > 0.01) {
                ctx.globalAlpha = featA;
                ctx.strokeStyle = css(col, 1);
                ctx.lineWidth = lw;
                const U = D;                           // unit = glyph box
                ctx.beginPath(); ctx.moveTo(cx - 0.22 * U, cy - 0.12 * U); ctx.lineTo(cx - 0.22 * U, cy - 0.005 * U); ctx.stroke();
                ctx.beginPath(); ctx.moveTo(cx + 0.22 * U, cy - 0.12 * U); ctx.lineTo(cx + 0.22 * U, cy - 0.005 * U); ctx.stroke();
                ctx.beginPath(); ctx.moveTo(cx + 0.02 * U, cy - 0.12 * U); ctx.lineTo(cx + 0.02 * U, cy + 0.10 * U);
                ctx.quadraticCurveTo(cx + 0.02 * U, cy + 0.135 * U, cx - 0.04 * U, cy + 0.135 * U); ctx.stroke();
                ctx.beginPath(); ctx.arc(cx, cy - 0.10 * U, 0.37 * U, 0.31 * Math.PI, 0.69 * Math.PI); ctx.stroke();
            }

            // ---- check: dot first, then trim-path draw
            if (t >= 400) {
                const p = t < 440 ? 0.0 : Math.min(1, (t - 440) / 230);
                const poly = [[-0.38, 0.06], [-0.08, 0.36], [0.38, -0.32]];
                const R = D / 2;
                const seg = [Math.hypot(0.30, 0.30), Math.hypot(0.46, 0.68)];
                let rem = (seg[0] + seg[1]) * p;
                ctx.globalAlpha = 1; ctx.strokeStyle = css(col, 1); ctx.lineWidth = lw;
                ctx.beginPath(); ctx.moveTo(cx + poly[0][0] * R, cy + poly[0][1] * R);
                let lx = poly[0][0], ly = poly[0][1];
                for (let i = 1; i < poly.length && rem > 0; i++) {
                    const k = Math.min(1, rem / seg[i - 1]);
                    lx = poly[i - 1][0] + (poly[i][0] - poly[i - 1][0]) * k;
                    ly = poly[i - 1][1] + (poly[i][1] - poly[i - 1][1]) * k;
                    ctx.lineTo(cx + lx * R, cy + ly * R);
                    rem -= seg[i - 1];
                }
                if (p < 0.02) ctx.lineTo(cx + lx * R + 0.01, cy + ly * R);      // round cap = a dot on the first frames
                ctx.stroke();
            }
        }
    }
}
