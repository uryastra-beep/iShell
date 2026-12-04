import QtQuick
import "../mac"
import "Fmt.js" as Fmt

// Finder > AirDrop radar, 2026-12-03 reference (ref/airdrop-redesign): navy canvas, concentric rings every 24 px around the glyph disc,
// thin spokes (horizontal, vertical up, two diagonals at ~33 deg) that fade out, the disc at 57 % of the height, and the nearby people
// in a row under it (60 px pastel avatars, name + device type). The hint / chosen files / discoverability link sit in one line at the bottom.
Item {
    id: r
    property var app
    property bool dragging: false
    property string dropOn: ""
    clip: true
    // everything is drawn for a 800 x 584 canvas and grows with the window (u = 1 at the minimum size, up to 2.2)
    readonly property real u: Math.max(1, Math.min(2.2, Math.min(width / 800, height / 584)))
    readonly property real step: 24 * u
    readonly property real disc: 92 * u
    readonly property real av: 60 * u
    readonly property real pitch: 122 * u
    readonly property real ay: height - 112 * u                   // avatar centre line
    readonly property real cx: width / 2
    readonly property real cy: Math.round(Math.min(height * 0.573, ay - 100 * u))
    readonly property int rmax: Math.ceil(Math.hypot(width / 2, height) / step) + 1
    // `app.nearby` is a NEW array every time the daemon state is polled (~every second). As a Repeater model that destroys and rebuilds every
    // avatar each time (the picture flashed back to the grey silhouette). Keep the same array until the devices really change.
    readonly property var rawNearby: app ? app.nearby : []
    property var nearby: []
    property string nearSig: "\u0000"
    onRawNearbyChanged: syncNearby()
    function syncNearby() {
        const sig = rawNearby.map(d => [d.fp, d.alias, d.model, d.type].join("|")).join(";");
        if (sig !== nearSig) { nearSig = sig; nearby = rawNearby; }
    }
    readonly property var froms: [{ value: "none", label: "Nadie" }, { value: "favorites", label: "Solo favoritos" }, { value: "everyone", label: "Todos" }, { value: "custom", label: "Personalizado" }]
    readonly property string fromLabel: { const f = froms.find(o => o.value === (app && app.st ? app.st.receive_from : "")); return f ? f.label : "…"; }
    readonly property var pastel: ["#d6c8f2", "#b9e5d0", "#b8e0f0", "#f4dfa4", "#f5cba6", "#f2c0d4"]   // reference avatar discs: lavender, mint, sky, yellow, peach (+ rose)
    readonly property string line: dragging ? (dropOn ? "Suelta para enviar" : "Suelta para preparar el envío")
        : app && app.picked.length ? (app.picked.length === 1 ? app.picked[0].name : app.picked.length + " archivos listos · elige a quién enviarlos")
        : "AirDrop te permite compartir al instante con personas cercanas."

    function tintFor(d) { let h = 0; const k = (d.fp || d.alias || "?"); for (let i = 0; i < k.length; i++) h = (h * 31 + k.charCodeAt(i)) >>> 0; return pastel[h % pastel.length]; }
    function kindLabel(d) { const k = Fmt.deviceKind(d); return d.model || (k === "phone" ? "Móvil" : k === "desktop" ? "Ordenador" : k === "web" ? "Navegador" : k === "tablet" ? "Tableta" : "Dispositivo"); }
    // ---- new device: it is NOT drawn on arrival. When the radar ring crosses its "zone" a purple dot blinks there, then flies (elastic,
    // share-element) to its slot in the row while the dot cross-fades into its profile picture.
    property var spawned: ({})
    function hash(fp, salt) { let h = salt; const k = fp || "?"; for (let i = 0; i < k.length; i++) h = (h * 33 + k.charCodeAt(i)) >>> 0; return (h % 1000) / 1000; }
    function zoneFor(d) {   // polar point in the upper half, from the fingerprint (stable)
        const ang = (200 + 140 * hash(d.fp, 7)) * Math.PI / 180;
        const rmin = disc * 1.5, rmax = Math.max(rmin + 20, Math.min(cy - 44 * u, width / 2 - 44 * u));
        const rd = rmin + (rmax - rmin) * hash(d.fp, 13);
        return { rd: rd, x: cx + Math.cos(ang) * rd, y: cy + Math.sin(ang) * rd };
    }
    function checkPings() {
        if (!app) return;
        for (let i = 0; i < nearby.length; i++) {
            const d = nearby[i];
            if (app.revealed[d.fp] || spawned[d.fp]) continue;
            const z = zoneFor(d);
            if (pulse.pr < z.rd) continue;
            const n = nodes.itemAt(i); if (!n) continue;
            spawned[d.fp] = true;
            const t = n.mapToItem(r, r.pitch / 2, 6 * r.u + r.av / 2);
            travComp.createObject(r, { dev: d, x: z.x - av / 2, y: z.y - av / 2, tx: t.x, ty: t.y });
        }
    }
    Component {
        id: travComp
        Item {
            id: tv
            property var dev
            property real tx
            property real ty
            property bool flying: false
            property real d0: 1                  // distance of the whole trip
            property real px: 0                  // last position / speed samples for the squash & stretch
            property real py: 0
            property real spS: 0
            property real dirX: 1
            property real dirY: 0
            property real st: 1                  // stretch along the direction of motion (perpendicular = 1/sqrt(st): volume stays)
            readonly property real dotD: 14 * r.u
            // 0 at the start of the trip, 1 when it first reaches the slot; the dot -> picture cross-fade is finished at HALF of it
            readonly property real p: tv.d0 > 0 ? Math.max(0, Math.min(1, 1 - Math.hypot(tv.x + r.av / 2 - tv.tx, tv.y + r.av / 2 - tv.ty) / tv.d0)) : 1
            readonly property real mix: Math.min(1, tv.p * 2)
            width: r.av; height: r.av; z: 60
            FrameAnimation {   // speed -> stretch, braking -> squash; the lag is the "friction" that makes it wobble back
                running: tv.flying
                onTriggered: {
                    const dt = Math.max(0.001, frameTime);
                    const vx = (tv.x - tv.px) / dt, vy = (tv.y - tv.py) / dt;
                    tv.px = tv.x; tv.py = tv.y;
                    const sp = Math.hypot(vx, vy);
                    if (sp > 30) { tv.dirX = vx / sp; tv.dirY = vy / sp; }
                    const acc = (sp - tv.spS) / dt;
                    tv.spS = tv.spS + (sp - tv.spS) * 0.5;
                    const target = 1 + tv.spS / (2400 * r.u) + acc / (150000 * r.u);
                    tv.st = tv.st + (Math.max(0.72, Math.min(1.5, target)) - tv.st) * 0.38;
                }
            }
            Item {
                id: body
                anchors.fill: parent
                readonly property real q: 1 / Math.sqrt(tv.st)
                readonly property real a11: tv.st * tv.dirX * tv.dirX + q * tv.dirY * tv.dirY
                readonly property real a12: (tv.st - q) * tv.dirX * tv.dirY
                readonly property real a22: tv.st * tv.dirY * tv.dirY + q * tv.dirX * tv.dirX
                readonly property real c: r.av / 2
                transform: Matrix4x4 { matrix: Qt.matrix4x4(body.a11, body.a12, 0, body.c - (body.a11 * body.c + body.a12 * body.c),
                                                            body.a12, body.a22, 0, body.c - (body.a12 * body.c + body.a22 * body.c),
                                                            0, 0, 1, 0, 0, 0, 0, 1) }
                Rectangle { anchors.centerIn: parent; width: tv.dotD * 3; height: width; radius: width / 2; color: "#9b7bff"; opacity: dot.opacity * 0.22 * (1 - tv.mix) }
                Rectangle { id: dot; anchors.centerIn: parent; width: tv.dotD; height: width; radius: width / 2; color: "#9b7bff"; opacity: tv.flying ? 1 - tv.mix : body.blink }
                property real blink: 0
                AirAvatar { id: face; anchors.fill: parent; device: tv.dev; size: r.av; tint: r.tintFor(tv.dev); photoUrl: r.app.photoUrl(tv.dev)
                    opacity: tv.mix; scale: tv.dotD / r.av + (1 - tv.dotD / r.av) * tv.mix }
            }
            SequentialAnimation {
                running: true
                NumberAnimation { target: body; property: "blink"; to: 1; duration: 140; easing.type: Easing.OutQuad }
                SequentialAnimation {
                    loops: 3
                    NumberAnimation { target: body; property: "blink"; to: 0.15; duration: 170 }
                    NumberAnimation { target: body; property: "blink"; to: 1; duration: 170 }
                }
                ScriptAction { script: { tv.d0 = Math.hypot(tv.x + r.av / 2 - tv.tx, tv.y + r.av / 2 - tv.ty); tv.px = tv.x; tv.py = tv.y; tv.flying = true; } }
                ParallelAnimation {
                    NumberAnimation { target: tv; property: "x"; to: tv.tx - r.av / 2; duration: 1500; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
                    NumberAnimation { target: tv; property: "y"; to: tv.ty - r.av / 2; duration: 1500; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
                }
                ScriptAction { script: { tv.flying = false; r.app.markRevealed(tv.dev.fp); tv.destroy(); } }
            }
        }
    }

    function toPaths(urls) { return urls.map(u => decodeURIComponent(u.toString().replace(/^file:\/\//, ""))); }
    function fly(fp) {   // the bubbles leave the logo and go to the chosen device
        const n = nodes.itemAt(nearby.findIndex(d => d.fp === fp));
        if (!n) return;
        const p = n.mapToItem(r, r.pitch / 2, 6 * r.u + r.av / 2);
        launching = true; launchTimer.restart();
        for (let i = 0; i < bubbles.count; i++) {
            const b = bodies[bubbles.get(i).path]; if (!b) continue;
            b.launch = true; b.tx = p.x; b.ty = p.y; b.delay = i * 90;   // body first: the delegate reads it when "launch" flips
            bubbles.setProperty(i, "launch", true);
        }
    }
    Connections { target: r.app; function onFlyRequested(fp) { r.fly(fp); } function onPickedChanged() { r.syncBubbles(); } }
    Component.onCompleted: { syncNearby(); syncBubbles(); }

    Rectangle { anchors.fill: parent; color: AirStyle.bg }

    DropArea {
        anchors.fill: parent
        onEntered: r.dragging = true
        onExited: { r.dragging = false; r.dropOn = ""; }
        onDropped: drop => { r.dragging = false; r.dropOn = ""; r.app.addPicked(r.toPaths(drop.urls)); }
    }

    // soft light behind the disc
    Canvas {
        x: r.cx - 200 * r.u; y: r.cy - 200 * r.u; width: 400 * r.u; height: 400 * r.u
        onWidthChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d"), k = r.u; ctx.reset();
            const g = ctx.createRadialGradient(200 * k, 200 * k, 40 * k, 200 * k, 200 * k, 200 * k);
            g.addColorStop(0, "rgba(86,96,168,0.30)"); g.addColorStop(1, "rgba(86,96,168,0)");
            ctx.fillStyle = g; ctx.fillRect(0, 0, 400 * k, 400 * k);
        }
    }

    Repeater {   // rings (first one just outside the disc)
        model: r.rmax
        delegate: Rectangle {
            required property int index
            readonly property real rad: r.step * (index + 1)
            visible: rad > r.disc / 2 + 18 * r.u
            x: r.cx - rad; y: r.cy - rad; width: rad * 2; height: rad * 2; radius: rad
            color: "transparent"; antialiasing: true
            border.width: 1
            border.color: r.dragging ? Qt.rgba(127 / 255, 141 / 255, 245 / 255, 0.40) : AirStyle.line
            Behavior on border.color { ColorAnimation { duration: 160 } }
        }
    }

    Repeater {   // spokes, fading outwards
        model: [0, 180, -90, -33, -147]
        delegate: Item {
            required property var modelData
            x: r.cx; y: r.cy; width: 0; height: 0; rotation: modelData
            Rectangle {
                x: r.disc / 2; y: -0.5; width: 640 * r.u; height: 1
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.11) }
                    GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0) }
                }
            }
        }
    }

    // radar pulse: a ring leaves the disc and fades out while it spreads, every 3 s
    Item {
        id: pulse
        property real pr: 0          // current radius, 0 = idle
        property real po: 0
        readonly property real maxR: Math.hypot(r.width / 2, r.height) * 0.92
        onPrChanged: if (po > 0.05) r.checkPings()
        Rectangle {   // soft halo
            visible: pulse.po > 0.01
            x: r.cx - pulse.pr - 3; y: r.cy - pulse.pr - 3; width: (pulse.pr + 3) * 2; height: width; radius: width / 2
            color: "transparent"; border.width: 6 * r.u; border.color: Qt.rgba(127 / 255, 141 / 255, 245 / 255, 0.10 * pulse.po)
        }
        Rectangle {
            visible: pulse.po > 0.01
            x: r.cx - pulse.pr; y: r.cy - pulse.pr; width: pulse.pr * 2; height: width; radius: width / 2
            color: "transparent"; antialiasing: true; border.width: 1.5; border.color: Qt.rgba(160 / 255, 170 / 255, 255 / 255, 0.55 * pulse.po)
        }
        ParallelAnimation {
            id: pulseAnim
            NumberAnimation { target: pulse; property: "pr"; from: r.disc / 2; to: pulse.maxR; duration: 2600; easing.type: Easing.OutSine }
            NumberAnimation { target: pulse; property: "po"; from: 1; to: 0; duration: 2600; easing.type: Easing.OutQuad }
        }
        Timer { interval: 3000; repeat: true; running: r.visible; triggeredOnStart: true; onTriggered: pulseAnim.restart() }
    }

    Item {   // the disc: click to choose files
        id: core
        x: r.cx - r.disc / 2; y: r.cy - r.disc / 2; width: r.disc; height: r.disc
        scale: (cma.pressed ? 0.96 : (cma.containsMouse ? 1.03 : 1)) * r.bump
        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Canvas {
            anchors.fill: parent; antialiasing: true
            onWidthChanged: requestPaint()
            onPaint: {
                const ctx = getContext("2d"), s = width; ctx.reset();
                const g = ctx.createRadialGradient(s / 2, s * 0.42, 4, s / 2, s / 2, s / 2);
                g.addColorStop(0, "#3b4259"); g.addColorStop(1, "#262836");
                ctx.beginPath(); ctx.arc(s / 2, s / 2, s / 2 - 1, 0, Math.PI * 2); ctx.fillStyle = g; ctx.fill();
                const e = ctx.createLinearGradient(0, 0, 0, s);
                e.addColorStop(0, "rgba(176,184,236,0.75)"); e.addColorStop(0.55, "rgba(120,126,176,0.22)"); e.addColorStop(1, "rgba(120,126,176,0.10)");
                ctx.lineWidth = 1.2; ctx.strokeStyle = e; ctx.stroke();
            }
        }
        AirMark { anchors.centerIn: parent; size: 44 * r.u; color: cma.containsMouse ? "#8d96c4" : "#707aa8" }
        AirSpark { x: 62 * r.u; y: 20 * r.u; size: 9 * r.u; color: "#e9ecff"; opacity: 0.95 }
        AirSpark { x: 49 * r.u; y: 14 * r.u; size: 4 * r.u; color: "#aab4ff"; opacity: 0.7 }
        AirSpark { x: 21 * r.u; y: 66 * r.u; size: 4 * r.u; color: "#aab4ff"; opacity: 0.6 }
        Accessible.name: "Elegir archivos para enviar"; Accessible.role: Accessible.Button
        MouseArea { id: cma; anchors.fill: parent; hoverEnabled: true; onClicked: r.app.pick() }
    }

    // ---- chosen files: steady (not blinking) glass bubbles that float round the logo. Each one is a little body: a spring pulls it to its
    // orbit, a tangential push keeps it circling, bubbles push each other apart, and a slow drift makes it wobble like it floats.
    ListModel { id: bubbles }
    property var bodies: ({})
    property real tsec: 0
    property bool launching: false
    readonly property real bubD: 34 * u
    Timer { id: launchTimer; interval: 80; onTriggered: r.launching = false }
    function fileIcon(name) {
        const e = (name.split(".").pop() || "").toLowerCase();
        if (["png", "jpg", "jpeg", "webp", "gif", "bmp", "heic", "svg"].indexOf(e) >= 0) return "photo";
        if (["mp4", "mkv", "mov", "webm", "avi"].indexOf(e) >= 0) return "film";
        if (["mp3", "wav", "flac", "ogg", "m4a", "opus"].indexOf(e) >= 0) return "music.note";
        if (["zip", "7z", "rar", "tar", "gz", "xz"].indexOf(e) >= 0) return "shippingbox";
        return "document";
    }
    function syncBubbles() {
        if (!app) return;
        const want = {}; for (const f of app.picked) want[f.path] = true;
        const have = {};
        for (let i = 0; i < bubbles.count; i++) {
            const b = bubbles.get(i); have[b.path] = true;
            if (!want[b.path] && !b.leaving && !b.launch && !launching) bubbles.setProperty(i, "leaving", true);
        }
        for (const f of app.picked) {
            if (have[f.path]) continue;
            const ang = Math.random() * Math.PI * 2;
            bodies[f.path] = { x: cx + Math.cos(ang) * disc / 2, y: cy + Math.sin(ang) * disc / 2,
                               vx: Math.cos(ang) * 260 * u, vy: Math.sin(ang) * 260 * u, launch: false, tx: 0, ty: 0, d0: 1, delay: 0, sc: 1, seed: Math.random() * 6.28 };
            bubbles.append({ path: f.path, name: f.name, leaving: false, launch: false });
        }
    }
    function dropBubble(path) {
        for (let i = 0; i < bubbles.count; i++) if (bubbles.get(i).path === path) { bubbles.remove(i); break; }
        delete bodies[path];
    }
    function stepBubbles(dt) {
        const act = [];
        for (let i = 0; i < bubbles.count; i++) { const m = bubbles.get(i); const b = bodies[m.path]; if (b && !m.launch && !m.leaving) act.push(b); }
        const t = tsec;
        for (let i = 0; i < bubbles.count; i++) {
            const m = bubbles.get(i), b = bodies[m.path]; if (!b) continue;
            if (m.launch) continue;   // in flight: the bubble animates itself (same elastic trip as the purple dot)
            const k = act.indexOf(b); if (k < 0) continue;
            const lane = Math.floor(k / 7), R = disc / 2 + bubD / 2 + 18 * u + lane * bubD * 1.2;
            const rx = b.x - cx, ry = b.y - cy, dist = Math.max(1, Math.hypot(rx, ry));
            const ex = rx / dist, ey = ry / dist, tx = -ey, ty = ex;
            const vr = b.vx * ex + b.vy * ey, vt = b.vx * tx + b.vy * ty;
            const dir = lane % 2 ? -1 : 1, want = dir * 0.85 * R;             // ~0.85 rad/s around the logo
            let ar = 38 * (R - dist) - 6 * vr + 16 * u * Math.sin(t * 1.3 + b.seed * 3);
            let at = 2.6 * (want - vt) + 14 * u * Math.sin(t * 0.9 + b.seed);
            let ax = ex * ar + tx * at, ay = ey * ar + ty * at;
            for (const o of act) {   // soft collisions between bubbles
                if (o === b) continue;
                const ox = b.x - o.x, oy = b.y - o.y, od = Math.hypot(ox, oy), min = bubD * 1.08;
                if (od < min && od > 0.01) { const f = (min - od) * 70; ax += ox / od * f; ay += oy / od * f; }
            }
            b.vx += ax * dt; b.vy += ay * dt;
            b.x += b.vx * dt; b.y += b.vy * dt;
            const dd = Math.hypot(b.x - cx, b.y - cy), minR = disc / 2 + bubD / 2 + 4 * u;   // never inside the logo
            if (dd < minR) { b.x = cx + (b.x - cx) / dd * minR; b.y = cy + (b.y - cy) / dd * minR; }
        }
    }
    FrameAnimation {
        running: bubbles.count > 0
        onTriggered: {
            r.tsec += Math.min(frameTime, 0.033);
            r.stepBubbles(Math.min(frameTime, 0.033));
            for (let i = 0; i < bubbles.count; i++) {
                const it = bubRep.itemAt(i), b = r.bodies[bubbles.get(i).path];
                if (it && b) { it.body = b; if (!it.flying) { it.x = b.x - it.width / 2; it.y = b.y - it.height / 2; } }
            }
        }
    }
    Repeater {
        id: bubRep
        model: bubbles
        delegate: Item {
            id: bub
            required property string path
            required property string name
            required property bool leaving
            required property bool launch
            property var body: null
            property real appear: 0
            property bool flying: false
            property real d0: 1
            property real destX: 0       // trip target (centre), set when the flight starts: `body` is a plain object, bindings on it never update
            property real destY: 0
            property real delayMs: 0
            property real px: 0
            property real py: 0
            property real spS: 0
            property real dirX: 1
            property real dirY: 0
            property real st: 1
            readonly property real prog: flying && d0 > 0 ? Math.max(0, Math.min(1, 1 - Math.hypot(bub.x + bub.width / 2 - bub.destX, bub.y + bub.height / 2 - bub.destY) / d0)) : 0
            width: r.bubD; height: r.bubD
            scale: appear * (1 - 0.6 * Math.max(0, bub.prog - 0.4) / 0.6)
            opacity: flying ? 1 - Math.max(0, Math.min(1, (bub.prog - 0.55) / 0.4)) : 1
            transformOrigin: Item.Center
            onLaunchChanged: if (launch && body) {
                bub.destX = body.tx; bub.destY = body.ty; bub.delayMs = body.delay;
                bub.d0 = Math.max(1, Math.hypot(bub.x + bub.width / 2 - bub.destX, bub.y + bub.height / 2 - bub.destY));
                bub.px = bub.x; bub.py = bub.y; bub.flying = true; trip.start();
            }
            // same elastic trip + squash & stretch as the purple dot (travComp), slower
            SequentialAnimation {
                id: trip
                PauseAnimation { duration: bub.delayMs }
                ParallelAnimation {
                    NumberAnimation { target: bub; property: "x"; to: bub.destX - bub.width / 2; duration: 1500; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
                    NumberAnimation { target: bub; property: "y"; to: bub.destY - bub.height / 2; duration: 1500; easing.type: Easing.OutElastic; easing.amplitude: 1; easing.period: 0.5 }
                }
                ScriptAction { script: r.dropBubble(bub.path) }
            }
            FrameAnimation {
                running: bub.flying
                onTriggered: {
                    const dt = Math.max(0.001, frameTime);
                    const vx = (bub.x - bub.px) / dt, vy = (bub.y - bub.py) / dt;
                    bub.px = bub.x; bub.py = bub.y;
                    const sp = Math.hypot(vx, vy);
                    if (sp > 30) { bub.dirX = vx / sp; bub.dirY = vy / sp; }
                    const acc = (sp - bub.spS) / dt;
                    bub.spS = bub.spS + (sp - bub.spS) * 0.5;
                    const target = 1 + bub.spS / (2400 * r.u) + acc / (150000 * r.u);
                    bub.st = bub.st + (Math.max(0.72, Math.min(1.5, target)) - bub.st) * 0.38;
                }
            }
            readonly property real q: 1 / Math.sqrt(bub.st)
            readonly property real a11: bub.st * bub.dirX * bub.dirX + q * bub.dirY * bub.dirY
            readonly property real a12: (bub.st - q) * bub.dirX * bub.dirY
            readonly property real a22: bub.st * bub.dirY * bub.dirY + q * bub.dirX * bub.dirX
            readonly property real c: width / 2
            transform: Matrix4x4 { matrix: Qt.matrix4x4(bub.a11, bub.a12, 0, bub.c - (bub.a11 * bub.c + bub.a12 * bub.c),
                                                        bub.a12, bub.a22, 0, bub.c - (bub.a12 * bub.c + bub.a22 * bub.c),
                                                        0, 0, 1, 0, 0, 0, 0, 1) }
            NumberAnimation on appear { running: !bub.leaving; to: 1; duration: 340; easing.type: Easing.OutBack; easing.overshoot: 1.6 }
            NumberAnimation on appear { running: bub.leaving; to: 0; duration: 220; easing.type: Easing.InQuad; onFinished: r.dropBubble(bub.path) }
            z: 20
            Rectangle {   // glass sphere
                anchors.fill: parent; radius: width / 2
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(0.66, 0.70, 1, 0.34) }
                    GradientStop { position: 1; color: Qt.rgba(0.36, 0.40, 0.80, 0.14) }
                }
                border.width: 1.2; border.color: Qt.rgba(0.78, 0.81, 1, 0.55)
            }
            Rectangle { x: parent.width * 0.2; y: parent.height * 0.13; width: parent.width * 0.34; height: parent.height * 0.18; radius: height / 2; rotation: -28; color: Qt.rgba(1, 1, 1, 0.38) }   // highlight
            MacIcon { anchors.centerIn: parent; symbol: r.fileIcon(bub.name); size: bub.width * 0.46; color: "#dfe3ff" }
            MouseArea { id: bma; anchors.fill: parent; hoverEnabled: true }
            Rectangle {   // name on hover
                visible: bma.containsMouse; z: 5
                anchors.horizontalCenter: parent.horizontalCenter; y: parent.height + 4
                width: bn.implicitWidth + 12; height: bn.implicitHeight + 6; radius: 6; color: AirStyle.popup
                Text { id: bn; anchors.centerIn: parent; text: bub.name; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tXs }
            }
        }
    }

    // ---- incoming files (while this view is open): the same bubbles, backwards. They leave the sender's avatar and sink into the logo.
    // Pace follows the real transfer: flight time = 1.3 s at >= 1.5 MB/s, up to 3.2x longer when it is slow; new bubbles stop when the
    // rest of the file would arrive before they do, so the last one lands about when the file is complete.
    property real bump: 1
    property var inState: ({})
    SequentialAnimation { id: bumpAnim
        NumberAnimation { target: r; property: "bump"; to: 1.07; duration: 90; easing.type: Easing.OutQuad }
        NumberAnimation { target: r; property: "bump"; to: 1; duration: 320; easing.type: Easing.OutBack; easing.overshoot: 2 }
    }
    function flightMs(sp) { return 1300 * Math.max(1, Math.min(3.2, sp > 0 ? 1.5e6 / sp : 1)); }
    function inLanded(id) { const s = inState[id]; if (s && s.flying > 0) s.flying--; bumpAnim.restart(); }
    function spawnIn(t, s, dur) {
        let sx = cx, sy = ay;
        const i = nearby.findIndex(d => d.fp === t.fp), n = i >= 0 ? nodes.itemAt(i) : null;
        if (n) { const p = n.mapToItem(r, r.pitch / 2, 6 * r.u + r.av / 2); sx = p.x; sy = p.y; }
        const f = t.files && t.files.length ? t.files[s.count % t.files.length] : null;
        s.count++; s.flying++; s.last = Date.now();
        inComp.createObject(r, { tid: t.id, fname: f ? f.name : "", sx: sx, sy: sy, x: sx - bubD / 2, y: sy - bubD / 2, dur: dur });
    }
    function tickIncoming() {
        if (!app || !app.st) return;
        const now = Date.now();
        for (const t of app.st.transfers) {
            if (t.dir !== "in") continue;
            let s = inState[t.id];
            if (!s) { s = inState[t.id] = { last: 0, flying: 0, count: 0, finished: t.state !== "receiving" && t.state !== "pending" && t.state !== "queued", sp: 0, d: t.done, ts: now }; if (s.finished && t.state === "done" && t.end && Date.now() / 1000 - t.end < 5) s.finished = false; }
            if (t.state === "receiving") {
                if (t.done !== s.d) { const sp = (t.done - s.d) / Math.max(0.05, (now - s.ts) / 1000); s.sp = s.sp ? s.sp * 0.6 + sp * 0.4 : sp; s.d = t.done; s.ts = now; }
                const dur = flightMs(s.sp), rem = s.sp > 0 ? (t.total - t.done) / s.sp * 1000 : 1e9;
                if (s.flying < 3 && now - s.last > dur / 3 && rem > dur * 0.6) spawnIn(t, s, dur);
            } else if (t.state === "done" && !s.finished) {
                s.finished = true;
                if (s.count === 0) { const n = Math.min(3, t.files ? t.files.length : 1); for (let k = 0; k < n; k++) Qt.callLater(() => spawnIn(t, s, 1300)); }
            }
        }
    }
    Timer { interval: 120; repeat: true; running: !!r.app; onTriggered: r.tickIncoming() }
    Component {
        id: inComp
        Item {
            id: ib
            property string tid
            property string fname
            property real sx
            property real sy
            property real dur: 1300
            property real born: 0
            property real d0: Math.max(1, Math.hypot(sx - r.cx, sy - r.cy))
            property real px: x
            property real py: y
            property real spS: 0
            property real dirX: 1
            property real dirY: 0
            property real st: 1
            readonly property real prog: Math.max(0, Math.min(1, 1 - Math.hypot(ib.x + ib.width / 2 - r.cx, ib.y + ib.height / 2 - r.cy) / d0))
            width: r.bubD; height: r.bubD; z: 25
            transformOrigin: Item.Center
            scale: (0.55 + 0.45 * Math.min(1, prog * 4)) * (1 - 0.6 * Math.max(0, Math.min(1, (prog - 0.7) / 0.3)))
            opacity: born * (1 - Math.max(0, Math.min(1, (prog - 0.8) / 0.2)))
            NumberAnimation on born { to: 1; duration: 200 }
            SequentialAnimation {
                running: true
                ParallelAnimation {
                    NumberAnimation { target: ib; property: "x"; to: r.cx - ib.width / 2; duration: ib.dur; easing.type: Easing.InElastic; easing.amplitude: 1; easing.period: 0.5 }
                    NumberAnimation { target: ib; property: "y"; to: r.cy - ib.height / 2; duration: ib.dur; easing.type: Easing.InElastic; easing.amplitude: 1; easing.period: 0.5 }
                }
                ScriptAction { script: { r.inLanded(ib.tid); ib.destroy(); } }
            }
            FrameAnimation {
                running: true
                onTriggered: {
                    const dt = Math.max(0.001, frameTime);
                    const vx = (ib.x - ib.px) / dt, vy = (ib.y - ib.py) / dt;
                    ib.px = ib.x; ib.py = ib.y;
                    const sp = Math.hypot(vx, vy);
                    if (sp > 30) { ib.dirX = vx / sp; ib.dirY = vy / sp; }
                    const acc = (sp - ib.spS) / dt;
                    ib.spS = ib.spS + (sp - ib.spS) * 0.5;
                    const target = 1 + ib.spS / (2400 * r.u) + acc / (150000 * r.u);
                    ib.st = ib.st + (Math.max(0.72, Math.min(1.5, target)) - ib.st) * 0.38;
                }
            }
            readonly property real q: 1 / Math.sqrt(ib.st)
            readonly property real a11: ib.st * ib.dirX * ib.dirX + q * ib.dirY * ib.dirY
            readonly property real a12: (ib.st - q) * ib.dirX * ib.dirY
            readonly property real a22: ib.st * ib.dirY * ib.dirY + q * ib.dirX * ib.dirX
            readonly property real c: width / 2
            transform: Matrix4x4 { matrix: Qt.matrix4x4(ib.a11, ib.a12, 0, ib.c - (ib.a11 * ib.c + ib.a12 * ib.c),
                                                        ib.a12, ib.a22, 0, ib.c - (ib.a12 * ib.c + ib.a22 * ib.c),
                                                        0, 0, 1, 0, 0, 0, 0, 1) }
            Rectangle {
                anchors.fill: parent; radius: width / 2
                gradient: Gradient {
                    GradientStop { position: 0; color: Qt.rgba(0.66, 0.70, 1, 0.34) }
                    GradientStop { position: 1; color: Qt.rgba(0.36, 0.40, 0.80, 0.14) }
                }
                border.width: 1.2; border.color: Qt.rgba(0.78, 0.81, 1, 0.55)
            }
            Rectangle { x: parent.width * 0.2; y: parent.height * 0.13; width: parent.width * 0.34; height: parent.height * 0.18; radius: height / 2; rotation: -28; color: Qt.rgba(1, 1, 1, 0.38) }
            MacIcon { anchors.centerIn: parent; symbol: r.fileIcon(ib.fname); size: ib.width * 0.46; color: "#dfe3ff" }
        }
    }

    Item {   // nobody around
        visible: !!r.app && r.app.st !== null && r.nearby.length === 0
        x: r.cx - 190 * r.u; y: r.cy + r.disc / 2 + 22 * r.u; width: 380 * r.u; height: 48 * r.u
        Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "No se encontró a nadie"; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg * r.u; font.weight: Font.DemiBold }
        Text { y: 24 * r.u; width: parent.width; horizontalAlignment: Text.AlignHCenter; text: "Abre LocalSend en tu iPhone y déjalo en pantalla, en la misma red."; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd * r.u }
    }

    Flickable {   // people nearby, in a row under the disc
        id: strip
        x: 0; y: r.ay - 36 * r.u; width: r.width; height: 106 * r.u
        contentWidth: Math.max(width, row.width + 48 * r.u); contentHeight: height
        clip: true; flickableDirection: Flickable.HorizontalFlick; boundsBehavior: Flickable.StopAtBounds
        Row {
            id: row
            x: Math.max(24 * r.u, (strip.width - width) / 2)
            Repeater {
                id: nodes
                model: r.nearby
                delegate: Item {
                    id: node
                    required property var modelData
                    required property int index
                    readonly property var d: modelData
                    readonly property var t: r.app.latest(d.fp)
                    readonly property bool busy: t !== undefined && ["waiting", "sending", "queued"].indexOf(t.state) >= 0
                    readonly property bool hot: r.dropOn === d.fp
                    readonly property string status: r.app.sendLabel(t)
                    readonly property bool revealed: r.app.revealed[d.fp] === true   // false until its ping has flown in (see travComp)
                    width: r.pitch; height: 106 * r.u
                    Accessible.name: busy ? "Cancelar envío a " + d.alias : "Enviar a " + d.alias
                    Accessible.role: Accessible.Button
                    Item {
                        x: (r.pitch - r.av) / 2; y: 6 * r.u; width: r.av; height: r.av
                        opacity: node.revealed ? 1 : 0
                        scale: ma.pressed ? 0.96 : (ma.containsMouse ? 1.04 : 1)
                        Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                        AirAvatar { anchors.fill: parent; device: node.d; size: r.av; tint: r.tintFor(node.d); photoUrl: r.app.photoUrl(node.d)
                            progress: node.t && node.t.state === "sending" ? r.app.pct(node.t) : (node.t && node.t.state === "done" ? 1 : -1) }
                        Rectangle { visible: node.hot; anchors.fill: parent; anchors.margins: -3; radius: width / 2; color: "transparent"; border.width: 3 * r.u; border.color: AirStyle.accent }
                    }
                    Text {
                        x: 4 * r.u; y: 72 * r.u; width: r.pitch - 8 * r.u; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        opacity: node.revealed ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        text: node.d.alias; color: node.busy ? AirStyle.accent : "#e8e9f1"
                        font.family: AirStyle.font; font.pixelSize: AirStyle.tMd * r.u
                    }
                    Text {
                        x: 4 * r.u; y: 89 * r.u; width: r.pitch - 8 * r.u; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                        opacity: node.revealed ? 1 : 0; Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                        text: node.status !== "" ? node.status : r.kindLabel(node.d)
                        font.family: AirStyle.font; font.pixelSize: AirStyle.tXs * r.u
                        color: node.t && node.t.state === "done" ? AirStyle.ok : (node.t && ["declined", "error", "busy"].indexOf(node.t.state) >= 0 ? AirStyle.bad : AirStyle.faint)
                    }
                    MouseArea { id: ma; anchors.fill: parent; enabled: node.revealed; hoverEnabled: true; acceptedButtons: Qt.LeftButton | Qt.RightButton; onClicked: m => { if (m.button === Qt.RightButton) r.app.choosePhoto(node.d); else r.app.sendTo(node.d, null); } }
                    DropArea {
                        anchors.fill: parent; enabled: node.revealed
                        onEntered: { r.dragging = true; r.dropOn = node.d.fp; }
                        onExited: { if (r.dropOn === node.d.fp) r.dropOn = ""; }
                        onDropped: drop => { r.dragging = false; r.dropOn = ""; r.app.sendTo(node.d, r.toPaths(drop.urls)); }
                    }
                }
            }
        }
    }

    Item {   // one line at the bottom: what is going on + who can discover me
        id: link
        x: r.cx - width / 2; y: r.height - 34 * r.u; width: lrow.width + 8; height: 22 * r.u
        Row {
            id: lrow; anchors.centerIn: parent; spacing: 6
            Text { text: r.line; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm * r.u; elide: Text.ElideMiddle; width: Math.min(implicitWidth, Math.max(200, r.width - 330 * r.u)) }
            Text { text: "·"; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm * r.u }
            Row {
                spacing: 2
                Text { text: "Permitir que me descubran: " + r.fromLabel; color: AirStyle.accent; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm * r.u; opacity: lma.containsMouse ? 0.85 : 1 }
                MacIcon { anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.down"; size: 10 * r.u; color: AirStyle.accent }
            }
        }
        Accessible.name: "Permitir que me descubran"; Accessible.role: Accessible.Button
        MouseArea { id: lma; x: lrow.x + lrow.width - 190 * r.u; width: 198 * r.u; height: parent.height; hoverEnabled: true; onClicked: menu.opened ? menu.close() : menu.open() }
        AirMenu {
            id: menu
            parent: link; minWidth: 180
            x: link.width - width; y: -height - 6
            items: r.froms.map(o => ({ label: o.label, check: r.app && r.app.st ? r.app.st.receive_from === o.value : false }))
            onChosen: i => r.app.saveSettings({ receive_from: r.froms[i].value }, "")
        }
    }

    Rectangle {   // a document flies from the glyph to the chosen device
        id: flyer
        width: 28 * r.u; height: 34 * r.u; radius: 5; color: "#e8e8f0"; opacity: 0
    }
    ParallelAnimation {
        id: flyAnim
        NumberAnimation { id: flyX; target: flyer; property: "x"; duration: 460; easing.type: Easing.OutCubic }
        NumberAnimation { id: flyY; target: flyer; property: "y"; duration: 460; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "scale"; to: 0.3; duration: 460; easing.type: Easing.OutCubic }
        NumberAnimation { target: flyer; property: "opacity"; to: 0; duration: 460; easing.type: Easing.OutCubic }
    }
}
