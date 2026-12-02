import QtQuick
import Quickshell.Io
import "../"

// System (small): CPU with a one-minute history, memory and disk, read from /proc every 2 seconds.
DWCard {
    id: w
    readonly property int history: 30
    property var cpu: []
    property real lastIdle: 0
    property real lastTotal: 0
    property real memUsed: 0     // GB
    property real memTotal: 0
    property real disk: -1       // % used of /
    readonly property real nowCpu: cpu.length ? cpu[cpu.length - 1] : 0

    Process {
        id: sampler
        command: ["sh", "-c", "head -1 /proc/stat; awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END{print t, a}' /proc/meminfo; df -P / | awk 'NR==2{print $5}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const l = text.trim().split("\n");
                if (l.length < 3) return;
                const f = l[0].trim().split(/\s+/).slice(1).map(Number);
                const idle = f[3] + (f[4] || 0), total = f.reduce((a, b) => a + b, 0);
                if (w.lastTotal > 0 && total > w.lastTotal) {
                    const load = 100 * (1 - (idle - w.lastIdle) / (total - w.lastTotal));
                    const c = w.cpu.concat([Math.max(0, Math.min(100, load))]);
                    w.cpu = c.slice(Math.max(0, c.length - w.history));
                }
                w.lastIdle = idle; w.lastTotal = total;
                const m = l[1].trim().split(/\s+/).map(Number);
                w.memTotal = m[0] / 1048576; w.memUsed = (m[0] - m[1]) / 1048576;
                w.disk = parseInt(l[2]);
            }
        }
    }
    Timer { interval: 2000; running: true; repeat: true; triggeredOnStart: true; onTriggered: sampler.running = true }

    DWText { x: 16; y: 14; text: "CPU"; kind: "semibold"; font.pixelSize: 11; color: w.fg2 }
    DWText { x: 15; y: 26; text: Math.round(w.nowCpu) + "%"; kind: "semibold"; font.pixelSize: 26; color: w.fg }

    Canvas {
        id: graph
        x: 16; y: 62; width: w.width - 32; height: 30
        property var series: w.cpu
        property color lineC: w.blue
        property color gridC: w.sep
        onSeriesChanged: requestPaint()
        onLineCChanged: requestPaint()
        onGridCChanged: requestPaint()
        onPaint: {
            const g = getContext("2d"), W = width, H = height;
            g.reset();
            g.strokeStyle = gridC; g.lineWidth = 1;
            for (let i = 1; i <= 3; i++) { g.beginPath(); g.moveTo(0, H * i / 4 + 0.5); g.lineTo(W, H * i / 4 + 0.5); g.stroke(); }
            const s = series; if (s.length < 2) return;
            let max = 40; for (const v of s) max = Math.max(max, v * 1.25);
            const step = W / (w.history - 1), x0 = W - step * (s.length - 1);
            g.beginPath();
            for (let i = 0; i < s.length; i++) { const x = x0 + i * step, y = H - s[i] / max * H; if (i) g.lineTo(x, y); else g.moveTo(x, y); }
            const lx = x0 + (s.length - 1) * step;
            g.lineTo(lx, H); g.lineTo(x0, H); g.closePath();
            g.fillStyle = Qt.rgba(lineC.r, lineC.g, lineC.b, 0.235); g.fill();
            g.beginPath();
            for (let i = 0; i < s.length; i++) { const x = x0 + i * step, y = H - s[i] / max * H; if (i) g.lineTo(x, y); else g.moveTo(x, y); }
            g.strokeStyle = lineC; g.lineWidth = 1.5; g.lineJoin = "round"; g.stroke();
            g.fillStyle = lineC; g.beginPath(); g.arc(lx - 1.5, H - s[s.length - 1] / max * H, 2.2, 0, Math.PI * 2); g.fill();
        }
    }

    component Meter: Item {
        id: m
        property string name
        property string value
        property real fraction
        property color tint
        property real rowTop
        DWText { x: 16; y: m.rowTop; width: 70; text: m.name; kind: "semibold"; font.pixelSize: 11; color: w.fg }
        DWText { x: w.width - 16 - 90; y: m.rowTop; width: 90; horizontalAlignment: Text.AlignRight; text: m.value; font.pixelSize: 11; color: w.fg2 }
        Rectangle { x: 16; y: m.rowTop + 16; width: w.width - 32; height: 5; radius: 2.5; color: w.fill }
        Rectangle { visible: m.fraction > 0; x: 16; y: m.rowTop + 16; width: Math.max(5, (w.width - 32) * Math.min(1, m.fraction)); height: 5; radius: 2.5; color: m.tint }
    }
    Meter { name: "Memory"; rowTop: 100; tint: w.purple; value: w.memUsed.toFixed(1) + " of " + Math.round(w.memTotal) + " GB"; fraction: w.memTotal > 0 ? w.memUsed / w.memTotal : 0 }
    Meter { name: "Disk /"; rowTop: 126; tint: w.orange; value: w.disk < 0 ? "—" : w.disk + "% used"; fraction: w.disk < 0 ? 0 : w.disk / 100 }
}
