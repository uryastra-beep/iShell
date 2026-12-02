pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Estado COMPARTIDO por todas las WallBackdrop de un mismo proceso Quickshell (perf 2026-11-15).
// Antes cada instancia (por reloj, por pantalla del Dock/isla) hacia su propio pgrep x2, su propio cava,
// su propia paleta/animacion de colores y su propio reloj de 33 ms. Ahora hay uno por proceso.
// Las WallBackdrop se registran con acquire()/release() (users) cuando estan `active`.
Singleton {
    id: s
    property int users: 0
    function acquire() { s.users += 1; }
    function release() { s.users = Math.max(0, s.users - 1); }

    // ---- que wallpaper "vivo" corre (un solo pgrep por 3 s, antes eran 2 por instancia) ----
    property bool lavaOn: false
    property bool artOn: false
    Process {
        id: probe
        command: ["pgrep", "-af", "^quickshell -c (lava|art)-wallpaper"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lava = /(^|\n)\d+ quickshell -c lava-wallpaper/.test(text);
                const art = /(^|\n)\d+ quickshell -c art-wallpaper/.test(text);
                if (lava !== s.lavaOn) s.lavaOn = lava;
                if (art !== s.artOn) s.artOn = art;
            }
        }
    }
    Timer {
        interval: 3000; running: s.users > 0; repeat: true; triggeredOnStart: true
        onTriggered: if (!probe.running) probe.running = true
    }

    // ---- paleta de la lava (misma logica que lava-wallpaper) ----
    readonly property var defaults: ["#a855f7", "#7552b3", "#5b3a9e", "#c084fc", "#3b2470", "#8b5cf6", "#2a1a4e"]
    property var target: defaults.map(h => Qt.color(h))
    property var weights: [1, 1, 1, 1, 1, 1, 1]
    property color k0: target[0]; property color k1: target[1]; property color k2: target[2]; property color k3: target[3]
    property color k4: target[4]; property color k5: target[5]; property color k6: target[6]
    Behavior on k0 { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } }
    Behavior on k1 { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } }
    Behavior on k2 { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } }
    Behavior on k3 { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } }
    Behavior on k4 { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } }
    Behavior on k5 { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } }
    Behavior on k6 { ColorAnimation { duration: 800; easing.type: Easing.InOutQuad } }
    FileView {
        path: "/tmp/lava-palette.json"
        watchChanges: s.lavaOn && s.users > 0
        onFileChanged: reload()
        onLoaded: {
            try {
                const j = JSON.parse(text());
                const mx = Math.max(...j.map(e => e.w), 0.0001);
                s.target = j.slice(0, 7).map(e => Qt.color("#" + e.hex));
                s.weights = j.slice(0, 7).map(e => e.w / mx);
            } catch (e) {}
        }
    }
    readonly property real pulseGain: {
        let white = 0;
        for (const c of target) {
            const mx = Math.max(c.r, c.g, c.b), mn = Math.min(c.r, c.g, c.b);
            const sat = mx > 0 ? (mx - mn) / mx : 0;
            const w = Math.max(0, Math.min(1, (mx - 0.65) / 0.25)) * Math.max(0, Math.min(1, (0.45 - sat) / 0.3));
            white = Math.max(white, w);
        }
        return 1.0 - 0.7 * white;
    }

    // ---- graves (un solo cava por proceso) ----
    property real bass: 0
    property real bassAvg: 0
    property real loud: 0
    property real loudAvg: 0
    Process {
        id: cavaProc
        running: s.lavaOn && s.users > 0
        command: ["cava", "-p", Quickshell.env("HOME") + "/.config/quickshell/lava-wallpaper/cava.conf"]
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => {
                const p = data.split(";").filter(x => x.length > 0).map(x => parseInt(x, 10) || 0);
                if (p.length < 2) return;
                const b = (p[0] + p[1]) / 2 / 1000;
                s.bassAvg = s.bassAvg * 0.98 + b * 0.02;
                s.bass = Math.min(1, Math.max(0, b - s.bassAvg * 1.15 - 0.05) * 3.5);
                const l = p.reduce((a, v) => a + v, 0) / p.length / 1000;
                s.loudAvg = s.loudAvg * 0.98 + l * 0.02;
                s.loud = Math.min(1, Math.max(0, l - s.loudAvg * 1.15 - 0.04) * 3.5);
            }
        }
        onExited: cavaRestart.restart()
    }
    Timer { id: cavaRestart; interval: 500; onTriggered: cavaProc.running = s.lavaOn && s.users > 0 }

    // ---- reloj de pared compartido (mismo valor en todas las copias) ----
    property real t: (Date.now() % 100000000) / 1000
    Timer { interval: 33; running: s.lavaOn && s.users > 0; repeat: true; onTriggered: s.t = (Date.now() % 100000000) / 1000 }
}
