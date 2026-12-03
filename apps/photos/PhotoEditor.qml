import QtQuick
import QtQuick.Controls.impl as Impl
import QtMultimedia
import Quickshell
import Quickshell.Io
import "../../"
import "../screenshot"

// Photos editor, replica of the iPhone's (refs: the owner's screen recordings of iOS Photos, ref/photos-edit/).
// Tabs: Video (videos only: trim, speed, mute), Ajustar (16 adjustments + dial), Filtros (10 filters + intensity), Recortar (straighten dial,
// flip, rotate, aspect presets). Edits are non-destructive until "Listo": the original is kept in ~/.local/share/ishell/photos-originals.
// Pixels are processed on a Canvas (preview at <= 1100 px, export at full resolution); videos are exported with ffmpeg.
Item {
    id: ed
    property string path: ""
    property bool isVideo: false
    property string look: "system"                    // system | dark | light
    readonly property bool dk: look === "dark" || (look === "system" && PhotoStyle.dark)
    signal closed()
    signal saved(string path)

    // opaque, and it swallows the pointer: nothing of the Photos window may show (or react) behind the editor
    Rectangle { anchors.fill: parent; color: ed.bg; z: -50 }
    MouseArea { anchors.fill: parent; z: -49; hoverEnabled: true; acceptedButtons: Qt.AllButtons; onWheel: w => w.accepted = true }
    // ---- palette
    readonly property color bg: dk ? "#000000" : "#f2f2f7"
    readonly property color pill: dk ? "#2b2b2d" : "#ffffff"
    readonly property color pillEdge: dk ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color ink: dk ? "#ffffff" : "#000000"
    readonly property color dim: dk ? "#8e8e93" : "#6c6c70"
    readonly property color yellow: "#ffd60a"
    readonly property string fam: Theme.fontFamily

    // ---- edit state
    readonly property var toolNames: ["Automática", "Exposición", "Luminosidad", "Luces", "Sombras", "Contraste", "Brillo", "Punto negro", "Saturación", "Vivacidad", "Calidez", "Tinte", "Nitidez", "Definición", "Reducción de ruido", "Degradado"]
    readonly property var toolKeys: ["auto", "exposure", "brilliance", "highlights", "shadows", "contrast", "brightness", "blackpoint", "saturation", "vibrance", "warmth", "tint", "sharpness", "definition", "noise", "vignette"]
    readonly property var filterNames: ["Original", "Vívido", "Vívido cálido", "Vívido frío", "Dramático", "Dramático cálido", "Dramático frío", "Mono", "Plateado", "Noir"]
    // filter grade: [saturation, contrast, gamma, red shift, blue shift, gray (0|1), lift]
    readonly property var filterGrade: [[1, 1, 1, 0, 0, 0, 0], [1.3, 1.1, 1, 0, 0, 0, 0], [1.3, 1.1, 1, 0.07, -0.07, 0, 0], [1.3, 1.1, 1, -0.07, 0.08, 0, 0],
        [0.75, 1.35, 1.15, 0, 0, 0, 0], [0.75, 1.35, 1.15, 0.07, -0.07, 0, 0], [0.75, 1.35, 1.15, -0.07, 0.08, 0, 0],
        [0, 1.05, 1, 0, 0, 1, 0], [0, 0.9, 0.95, 0, 0, 1, 0.07], [0, 1.5, 1.2, 0, 0, 1, 0]]
    readonly property var aspects: [{ id: "orig", t: "Original" }, { id: "free", t: "Estilo libre" }, { id: "1:1", t: "Cuadrado", r: 1 }, { id: "wall", t: "Fondo de pantalla", r: 9 / 19.5 },
        { id: "9:16", t: "9:16", r: 9 / 16 }, { id: "4:5", t: "4:5", r: 4 / 5 }, { id: "5:7", t: "5:7", r: 5 / 7 }, { id: "3:4", t: "3:4", r: 3 / 4 }, { id: "3:5", t: "3:5", r: 3 / 5 }, { id: "2:3", t: "2:3", r: 2 / 3 }]
    function blank() { return { adj: { auto: 0, exposure: 0, brilliance: 0, highlights: 0, shadows: 0, contrast: 0, brightness: 0, blackpoint: 0, saturation: 0, vibrance: 0, warmth: 0, tint: 0, sharpness: 0, definition: 0, noise: 0, vignette: 0 },
        filt: 0, fint: 100, angle: 0, rot: 0, flip: false, aspect: "orig", portrait: true, crop: { x: 0, y: 0, w: 1, h: 1 }, speed: 100, muted: false, t0: 0, t1: 1, persV: 0, persH: 0, redeye: [] }; }
    property var st: blank()
    property var hist: [JSON.stringify(blank())]
    property var histLabel: ["Original"]
    property int hi: 0
    property string tab: isVideo ? "video" : "adjust"
    property int tool: 1
    property string menu: ""                         // "" | more | aspect | speed | look
    property string toast: ""
    readonly property bool edited: JSON.stringify(st) !== JSON.stringify(blank()) || marked !== ""

    function commit(label) { hist = hist.slice(0, hi + 1).concat([JSON.stringify(st)]); histLabel = histLabel.slice(0, hi + 1).concat([label]); hi = hist.length - 1; }
    function undo() { if (hi > 0) { hi--; st = JSON.parse(hist[hi]); refit(); reprocess(); } }
    function redo() { if (hi < hist.length - 1) { hi++; st = JSON.parse(hist[hi]); refit(); reprocess(); } }
    function setSt(fn, label, final) { const s = JSON.parse(JSON.stringify(st)); fn(s); st = s; reprocess(); if (final) commit(label); }
    function flash(t) { toast = t; toastTimer.restart(); }
    Timer { id: toastTimer; interval: 2200; onTriggered: ed.toast = "" }
    function shq(s) { return "'" + String(s).replace(/'/g, "'\\''") + "'"; }
    function run(cmd) { sh.command = ["sh", "-c", cmd]; sh.running = true; }
    Process { id: sh }

    // ---- image + geometry (preview space; work space = after the 90° rotation)
    Image { id: base; source: ed.marked ? "file://" + ed.marked : ed.path && !ed.isVideo ? "file://" + ed.path : (ed.poster ? "file://" + ed.poster : ""); visible: false; cache: false; autoTransform: true; asynchronous: false
        onStatusChanged: if (status === Image.Ready) ed.loadAll(); }
    property string poster: ""
    property string marked: ""                         // "Marcado": the edits so far baked into this PNG, markup on top
    property string markupFile: ""
    property bool markupOpen: false
    property int markN: 0
    property var exportCb: null
    readonly property real sw: Math.max(1, base.implicitWidth)           // source size
    readonly property real sh2: Math.max(1, base.implicitHeight)
    readonly property real pk: Math.min(1, 1100 / Math.max(sw, sh2))      // preview scale
    readonly property real pw: Math.round(sw * pk)
    readonly property real ph: Math.round(sh2 * pk)
    readonly property bool odd: st.rot % 2 !== 0
    readonly property real wk: odd ? ph : pw                              // work image size (preview px)
    readonly property real hk: odd ? pw : ph
    function coverScale(a, w, h) { const r = Math.abs(a) * Math.PI / 180; return Math.cos(r) + Math.sin(r) * Math.max(w / h, h / w); }
    function persCover(s2) { return 1 / (1 - Math.max(Math.abs(s2.persV), Math.abs(s2.persH)) / 2); }
    readonly property real zs: coverScale(st.angle, wk, hk) * persCover(st)
    readonly property real cx: st.crop.x * wk; readonly property real cy: st.crop.y * hk
    readonly property real cw: st.crop.w * wk; readonly property real chh: st.crop.h * hk

    // the view (animated), in work px: what the stage shows
    property real vx: 0; property real vy: 0; property real vw: 1; property real vh: 1
    property bool animView: true
    Behavior on vx { enabled: ed.animView; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on vy { enabled: ed.animView; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on vw { enabled: ed.animView; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    Behavior on vh { enabled: ed.animView; NumberAnimation { duration: 320; easing.type: Easing.OutCubic } }
    function refit() { animView = true; vx = cx; vy = cy; vw = cw; vh = chh; }
    onWkChanged: Qt.callLater(refit)
    onHkChanged: Qt.callLater(refit)
    readonly property real stageK: Math.max(0.001, Math.min(stage.width / Math.max(1, vw), stage.height / Math.max(1, vh)))
    onVxChanged: view.requestPaint(); onVyChanged: view.requestPaint(); onVwChanged: view.requestPaint(); onVhChanged: view.requestPaint()
    onStChanged: view.requestPaint()

    // ---- pixel pipeline
    function boxBlur(src, w, h, r) {
        if (r < 1) return src;
        const out = new Uint8ClampedArray(src.length), tmp = new Uint8ClampedArray(src.length), n = 2 * r + 1;
        for (let y = 0; y < h; y++) for (let c = 0; c < 3; c++) {
            let s = 0; const row = y * w * 4;
            for (let x = -r; x <= r; x++) s += src[row + Math.min(w - 1, Math.max(0, x)) * 4 + c];
            for (let x = 0; x < w; x++) { tmp[row + x * 4 + c] = s / n; s += src[row + Math.min(w - 1, x + r + 1) * 4 + c] - src[row + Math.max(0, x - r) * 4 + c]; }
        }
        for (let x = 0; x < w; x++) for (let c = 0; c < 3; c++) {
            let s = 0;
            for (let y = -r; y <= r; y++) s += tmp[Math.min(h - 1, Math.max(0, y)) * w * 4 + x * 4 + c];
            for (let y = 0; y < h; y++) { out[y * w * 4 + x * 4 + c] = s / n; s += tmp[Math.min(h - 1, y + r + 1) * w * 4 + x * 4 + c] - tmp[Math.max(0, y - r) * w * 4 + x * 4 + c]; }
        }
        for (let i = 3; i < out.length; i += 4) out[i] = 255;
        return out;
    }
    // source with vertical / horizontal perspective: the picture is drawn in 1 px slices whose size changes linearly (a trapezoid)
    function drawSrc(c, img, w, h) {
        const pv = st.persV, phz = st.persH;
        if (!pv && !phz) { c.drawImage(img, 0, 0, w, h); return; }
        if (pv) { for (let y = 0; y < h; y++) { const f = 1 + pv * (y / h - 0.5); c.drawImage(img, 0, y, w, 1, (w - w * f) / 2, y, w * f, 1.5); } }
        else { for (let x = 0; x < w; x++) { const f = 1 + phz * (x / w - 0.5); c.drawImage(img, x, 0, 1, h, x, (h - h * f) / 2, 1.5, h * f); } }
    }
    function fixRedEye(d, w, h, pts) {   // desaturate the reddish pixels inside each tapped circle
        for (const q of pts) {
            const x0 = Math.max(0, Math.floor(q.x - q.r)), x1 = Math.min(w - 1, Math.ceil(q.x + q.r)), y0 = Math.max(0, Math.floor(q.y - q.r)), y1 = Math.min(h - 1, Math.ceil(q.y + q.r));
            for (let y = y0; y <= y1; y++) for (let x = x0; x <= x1; x++) {
                const dd = Math.hypot(x - q.x, y - q.y); if (dd > q.r) continue;
                const p = (y * w + x) * 4, r = d[p], g = d[p + 1], b = d[p + 2];
                if (r > 60 && r > g * 1.2 && r > b * 1.2) { const t = 1 - Math.max(0, dd / q.r - 0.7) / 0.3; const m = (g + b) / 2 * 0.8; d[p] += (m - r) * t; d[p + 1] += (g * 0.8 - g) * t; d[p + 2] += (b * 0.8 - b) * t; }
            }
        }
    }
    // tapped eyes are stored in source-normalised coordinates; map them through the same geometry the picture is drawn with
    function toCanvas(q, mode) {
        let x = q.u * pw - pw / 2, y = q.v * ph - ph / 2;
        const a = st.rot * Math.PI / 2, ca = Math.cos(a), sa = Math.sin(a);
        let rx = x * ca - y * sa, ry = x * sa + y * ca; if (st.flip) rx = -rx;
        rx *= zs; ry *= zs; const b = st.angle * Math.PI / 180, cb = Math.cos(b), sb = Math.sin(b);
        const wx = rx * cb - ry * sb + wk / 2, wy = rx * sb + ry * cb + hk / 2, rr = q.r * Math.min(pw, ph) * zs;
        if (mode === "view") return { x: (wx - (vx + vw / 2)) * stage.k + stage.width / 2, y: (wy - (vy + vh / 2)) * stage.k + stage.height / 2, r: rr * stage.k };
        const e = 1 / pk; return { x: wx * e - st.crop.x * wk * e, y: wy * e - st.crop.y * hk * e, r: rr * e };
    }
    function fromStage(px, py) {   // stage px -> source-normalised
        let wx = stage.wx(px) - wk / 2, wy = stage.wy(py) - hk / 2;
        const b = -st.angle * Math.PI / 180, cb = Math.cos(b), sb = Math.sin(b);
        let x = (wx * cb - wy * sb) / zs, y = (wx * sb + wy * cb) / zs; if (st.flip) x = -x;
        const a = -st.rot * Math.PI / 2, ca = Math.cos(a), sa = Math.sin(a);
        return { u: (x * ca - y * sa + pw / 2) / pw, v: (x * sa + y * ca + ph / 2) / ph };
    }
    property bool redMode: false
    property alias stageItem: stage
    function tapEye(mx, my) {
        const c = view.getContext("2d"), R = 0.035, rr = R * Math.min(pw, ph) * zs * stage.k;
        const x0 = Math.max(0, Math.round(mx - rr)), y0 = Math.max(0, Math.round(my - rr)), w2 = Math.max(1, Math.min(stage.width - x0, Math.round(rr * 2))), h2 = Math.max(1, Math.min(stage.height - y0, Math.round(rr * 2)));
        let found = 0; try { const d = c.getImageData(x0, y0, w2, h2).data; for (let i = 0; i < d.length; i += 4) if (d[i] > 90 && d[i] > d[i + 1] * 1.5 && d[i] > d[i + 2] * 1.5) found++; } catch (e) {}
        if (found < 6) { flash("No se encontraron ojos por corregir"); return; }
        const q = fromStage(mx, my); setSt(s => { s.redeye.push({ u: q.u, v: q.v, r: R }); }, "Ojo rojo", true);
    }
    function hasPixelEdits(s) { return s.redeye.length > 0 || s.filt > 0 || JSON.stringify(s.adj) !== JSON.stringify(blank().adj); }
    function process(img, w, h, s, pts) {
        if (pts && pts.length) fixRedEye(img.data, w, h, pts);
        const a = s.adj, d = img.data, g = filterGrade[s.filt], fi = s.fint / 100;
        const ex = Math.pow(2, a.exposure / 100 * 1.2), br = a.brightness / 100 * 0.18, ct = 1 + a.contrast / 100 * 0.7, bp = a.blackpoint / 100 * 0.15;
        const sat = 1 + a.saturation / 100, vib = a.vibrance / 100, wm = a.warmth / 100 * 0.16, ti = a.tint / 100 * 0.12;
        const bri = a.brilliance / 100 * 0.22, hl = a.highlights / 100 * 0.4, sh = a.shadows / 100 * 0.4, vg = a.vignette / 100;
        const any = JSON.stringify(a) !== JSON.stringify(blank().adj), useF = s.filt > 0 && fi > 0;
        if (any || useF) {
            const cxm = w / 2, cym = h / 2, md = Math.sqrt(cxm * cxm + cym * cym);
            for (let y = 0, p = 0; y < h; y++) for (let x = 0; x < w; x++, p += 4) {
                let r = d[p] / 255, gg = d[p + 1] / 255, b = d[p + 2] / 255;
                r *= ex; gg *= ex; b *= ex;
                let l = 0.299 * r + 0.587 * gg + 0.114 * b;
                const dl = bri * (0.5 - l) + sh * (1 - l) * (1 - l) + hl * l * l + br;
                r += dl; gg += dl; b += dl;
                r = (r - 0.5) * ct + 0.5; gg = (gg - 0.5) * ct + 0.5; b = (b - 0.5) * ct + 0.5;
                if (bp) { r = (r - bp) / (1 - bp); gg = (gg - bp) / (1 - bp); b = (b - bp) / (1 - bp); }
                l = 0.299 * r + 0.587 * gg + 0.114 * b;
                const mx = Math.max(r, gg, b), mn = Math.min(r, gg, b), sv = sat * (1 + vib * (1 - (mx - mn)));
                r = l + (r - l) * sv; gg = l + (gg - l) * sv; b = l + (b - l) * sv;
                r *= 1 + wm; b *= 1 - wm; gg *= 1 - ti; r *= 1 + ti * 0.5; b *= 1 + ti * 0.5;
                if (useF) {
                    const l2 = 0.299 * r + 0.587 * gg + 0.114 * b;
                    let r2 = l2 + (r - l2) * g[0], g2 = l2 + (gg - l2) * g[0], b2 = l2 + (b - l2) * g[0];
                    if (g[5]) { r2 = g2 = b2 = l2; }
                    r2 = (r2 - 0.5) * g[1] + 0.5 + g[3]; g2 = (g2 - 0.5) * g[1] + 0.5; b2 = (b2 - 0.5) * g[1] + 0.5 + g[4];
                    r2 = Math.pow(Math.max(0, r2), g[2]); g2 = Math.pow(Math.max(0, g2), g[2]); b2 = Math.pow(Math.max(0, b2), g[2]);
                    r2 = g[6] + r2 * (1 - g[6]); g2 = g[6] + g2 * (1 - g[6]); b2 = g[6] + b2 * (1 - g[6]);
                    r += (r2 - r) * fi; gg += (g2 - gg) * fi; b += (b2 - b) * fi;
                }
                if (vg) { const dx = x - cxm, dy = y - cym, t = Math.min(1, Math.max(0, (Math.sqrt(dx * dx + dy * dy) / md - 0.35) / 0.65)); const f = 1 - vg * 0.85 * t * t; r *= f; gg *= f; b *= f; }
                d[p] = r * 255; d[p + 1] = gg * 255; d[p + 2] = b * 255;
            }
        }
        const k = Math.max(w, h) / 1100;
        if (a.noise > 0) { const bl = boxBlur(d, w, h, Math.max(1, Math.round(1.5 * k))), m = a.noise / 100 * 0.8; for (let i = 0; i < d.length; i += 4) { d[i] += (bl[i] - d[i]) * m; d[i + 1] += (bl[i + 1] - d[i + 1]) * m; d[i + 2] += (bl[i + 2] - d[i + 2]) * m; } }
        if (a.sharpness !== 0) { const bl = boxBlur(d, w, h, Math.max(1, Math.round(1.5 * k))), m = a.sharpness / 100 * 1.5; for (let i = 0; i < d.length; i += 4) { d[i] += (d[i] - bl[i]) * m; d[i + 1] += (d[i + 1] - bl[i + 1]) * m; d[i + 2] += (d[i + 2] - bl[i + 2]) * m; } }
        if (a.definition !== 0) { const bl = boxBlur(d, w, h, Math.max(4, Math.round(12 * k))), m = a.definition / 100 * 0.9; for (let i = 0; i < d.length; i += 4) { d[i] += (d[i] - bl[i]) * m; d[i + 1] += (d[i + 1] - bl[i + 1]) * m; d[i + 2] += (d[i + 2] - bl[i + 2]) * m; } }
    }
    function autoValues() {   // "Automática": from the picture's own histogram
        const c = sampler.getContext("2d"); let d; try { d = c.getImageData(0, 0, 96, 96).data; } catch (e) { return null; }
        let sum = 0, n = 0, lo = 255, hi2 = 0;
        for (let i = 0; i < d.length; i += 64) { const l = 0.299 * d[i] + 0.587 * d[i + 1] + 0.114 * d[i + 2]; sum += l; n++; lo = Math.min(lo, l); hi2 = Math.max(hi2, l); }
        const mean = sum / n / 255;
        return { exposure: Math.round(Math.max(-60, Math.min(60, (0.46 - mean) * 120))), contrast: Math.round(Math.max(0, Math.min(40, (1 - (hi2 - lo) / 255) * 60))), shadows: mean < 0.4 ? 18 : 8, highlights: mean > 0.6 ? -18 : -6, vibrance: 14 };
    }
    function reprocess() { view.requestPaint(); }
    function loadAll() { Qt.callLater(refit);  view.loadImage(base.source); full.loadImage(base.source); sampler.loadImage(base.source); }
    // small canvas the "Automática" analysis reads
    Canvas { id: sampler; opacity: 0.001; z: -10; width: 96; height: 96; renderTarget: Canvas.Image; onImageLoaded: requestPaint(); onPaint: { if (isImageLoaded(base.source)) { const c = getContext("2d"); c.reset(); c.drawImage(base.source, 0, 0, 96, 96); } } }

    // ---- stage
    Item {
        id: stage
        anchors { left: parent.left; right: parent.right; leftMargin: 14; rightMargin: 14; top: parent.top; topMargin: 118; bottom: parent.bottom; bottomMargin: ed.tab === "crop" ? 214 : ed.tab === "video" ? 200 : 214 }
        readonly property real k: ed.stageK
        function sx(wx) { return width / 2 + (wx - (ed.vx + ed.vw / 2)) * k; }
        function sy(wy) { return height / 2 + (wy - (ed.vy + ed.vh / 2)) * k; }
        function wx(px) { return (px - width / 2) / k + ed.vx + ed.vw / 2; }
        function wy(py) { return (py - height / 2) / k + ed.vy + ed.vh / 2; }
        Canvas {
            id: view
            anchors.fill: parent; renderTarget: Canvas.Image
            onImageLoaded: requestPaint()
            onPaint: {
                const c = getContext("2d"); c.reset();
                if (!isImageLoaded(base.source)) return;
                const k = stage.k;
                c.translate(width / 2, height / 2); c.scale(k, k); c.translate(-(ed.vx + ed.vw / 2), -(ed.vy + ed.vh / 2));
                c.translate(ed.wk / 2, ed.hk / 2); c.rotate(ed.st.angle * Math.PI / 180); c.scale(ed.zs, ed.zs); c.scale(ed.st.flip ? -1 : 1, 1);
                c.rotate(ed.st.rot * Math.PI / 2); c.translate(-ed.pw / 2, -ed.ph / 2);
                c.imageSmoothingEnabled = true; ed.drawSrc(c, base.source, ed.pw, ed.ph);
                c.setTransform(1, 0, 0, 1, 0, 0);
                if (ed.hasPixelEdits(ed.st) && width > 1 && height > 1) { const img = c.getImageData(0, 0, width, height); ed.process(img, width, height, ed.st, ed.st.redeye.map(q => ed.toCanvas(q, 'view'))); c.putImageData(img, 0, 0, 0, 0, width, height); }
            }
        }
        // outside the crop: dim in the crop tab, black elsewhere
        readonly property color shade: ed.tab === "crop" ? (ed.dk ? "#b0000000" : "#b0f2f2f7") : ed.bg
        Rectangle { x: 0; y: 0; width: parent.width; height: Math.max(0, stage.sy(ed.cy)); color: stage.shade }
        Rectangle { x: 0; y: stage.sy(ed.cy + ed.chh); width: parent.width; height: Math.max(0, parent.height - y); color: stage.shade }
        Rectangle { x: 0; y: stage.sy(ed.cy); width: Math.max(0, stage.sx(ed.cx)); height: stage.sy(ed.cy + ed.chh) - y; color: stage.shade }
        Rectangle { x: stage.sx(ed.cx + ed.cw); y: stage.sy(ed.cy); width: Math.max(0, parent.width - x); height: stage.sy(ed.cy + ed.chh) - y; color: stage.shade }
        // rounded picture corners outside the crop tab
        VideoOutput { id: vo; visible: ed.isVideo && ed.tab === "video"; x: stage.sx(ed.cx); y: stage.sy(ed.cy); width: ed.cw * stage.k; height: ed.chh * stage.k; fillMode: VideoOutput.PreserveAspectFit }
        // crop frame
        Item {
            id: frame
            visible: ed.tab === "crop"
            x: stage.sx(ed.cx); y: stage.sy(ed.cy); width: ed.cw * stage.k; height: ed.chh * stage.k
            Repeater {   // grid (3x3, finer while straightening)
                model: 2
                delegate: Item { required property int index
                    Rectangle { x: (index + 1) * frame.width / 3; width: 1; height: frame.height; color: Qt.rgba(1, 1, 1, 0.3) }
                    Rectangle { y: (index + 1) * frame.height / 3; height: 1; width: frame.width; color: Qt.rgba(1, 1, 1, 0.3) } } }
            Repeater {   // corner brackets
                model: [[0, 0, 1, 1], [1, 0, -1, 1], [0, 1, 1, -1], [1, 1, -1, -1]]
                delegate: Item { required property var modelData
                    x: modelData[0] * frame.width; y: modelData[1] * frame.height
                    Rectangle { x: modelData[2] > 0 ? -1.5 : -22; y: modelData[3] > 0 ? -1.5 : -1.5; width: 23; height: 3; color: "white" }
                    Rectangle { x: -1.5; y: modelData[3] > 0 ? -1.5 : -22; width: 3; height: 23; color: "white" } }
            }
            Repeater {   // edge ticks
                model: [[0.5, 0, 0], [0.5, 1, 0], [0, 0.5, 1], [1, 0.5, 1]]
                delegate: Rectangle { required property var modelData
                    x: modelData[0] * frame.width - (modelData[2] ? 1.5 : 11); y: modelData[1] * frame.height - (modelData[2] ? 11 : 1.5); width: modelData[2] ? 3 : 22; height: modelData[2] ? 22 : 3; color: "white" }
            }
            Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.5) }
        }
        MouseArea { anchors.fill: parent; enabled: ed.redMode; z: 5; cursorShape: Qt.CrossCursor; onClicked: m => ed.tapEye(m.x, m.y) }
        // crop gestures: handles and the inside
        MouseArea {
            id: cropPad
            anchors.fill: parent; enabled: ed.tab === "crop"; hoverEnabled: true
            property string grab: ""; property real px: 0; property real py: 0; property var start: null
            function hit(x, y) {
                const l = frame.x, t = frame.y, r = l + frame.width, b = t + frame.height, e = 22;
                const nl = Math.abs(x - l) < e, nr = Math.abs(x - r) < e, nt = Math.abs(y - t) < e, nb = Math.abs(y - b) < e;
                if (x < l - e || x > r + e || y < t - e || y > b + e) return "";
                return (nt ? "t" : nb ? "b" : "") + (nl ? "l" : nr ? "r" : "") || "m";
            }
            onPressed: m => { grab = hit(m.x, m.y); px = stage.wx(m.x); py = stage.wy(m.y); start = ed.st.crop; ed.animView = false; }
            onPositionChanged: m => {
                if (!pressed) { const h = hit(m.x, m.y); cursorShape = h === "m" ? Qt.SizeAllCursor : h === "tl" || h === "br" ? Qt.SizeFDiagCursor : h === "tr" || h === "bl" ? Qt.SizeBDiagCursor : h === "t" || h === "b" ? Qt.SizeVerCursor : h ? Qt.SizeHorCursor : Qt.ArrowCursor; return; }
                if (!grab) return;
                const dxn = (stage.wx(m.x) - px) / ed.wk, dyn = (stage.wy(m.y) - py) / ed.hk, s = start, minS = 0.08;
                let x0 = s.x, y0 = s.y, x1 = s.x + s.w, y1 = s.y + s.h;
                if (grab === "m") { const w = s.w, h = s.h; x0 = Math.max(0, Math.min(1 - w, s.x + dxn)); y0 = Math.max(0, Math.min(1 - h, s.y + dyn)); x1 = x0 + w; y1 = y0 + h; }
                else {
                    if (grab.indexOf("l") >= 0) x0 = Math.max(0, Math.min(x1 - minS, s.x + dxn)); if (grab.indexOf("r") >= 0) x1 = Math.min(1, Math.max(x0 + minS, x1 + dxn));
                    if (grab.indexOf("t") >= 0) y0 = Math.max(0, Math.min(y1 - minS, s.y + dyn)); if (grab.indexOf("b") >= 0) y1 = Math.min(1, Math.max(y0 + minS, y1 + dyn));
                    const r = ed.lockRatio;   // locked aspect: width follows height
                    if (r > 0) { const hh = (y1 - y0) * ed.hk, w2 = hh * r / ed.wk; if (grab.indexOf("l") >= 0) x0 = Math.max(0, x1 - w2); else x1 = Math.min(1, x0 + w2); }
                }
                ed.st = Object.assign({}, ed.st, { crop: { x: x0, y: y0, w: x1 - x0, h: y1 - y0 } });
            }
            onReleased: { if (grab) { ed.commit("Recortar"); ed.refit(); } grab = ""; ed.animView = true; }
        }
    }
    readonly property real lockRatio: {
        const a = aspects.find(x => x.id === st.aspect); if (!a || a.id === "free") return 0;
        const r = a.id === "orig" ? wk / hk : (st.portrait ? a.r : 1 / a.r);
        return r;
    }
    function applyAspect(id) {
        setSt(s => {
            s.aspect = id;
            const a = aspects.find(x => x.id === id);
            if (id === "free") return;
            const r = id === "orig" ? wk / hk : (s.portrait ? a.r : 1 / a.r);
            let w = 1, h = wk / (r * hk); if (h > 1) { h = 1; w = hk * r / wk; }
            s.crop = { x: (1 - w) / 2, y: (1 - h) / 2, w: w, h: h };
        }, "Proporción", true);
        refit();
    }

    // ---- video
    property string vpos: "0"
    MediaPlayer { id: vp; source: ed.isVideo && ed.path ? "file://" + ed.path : ""; videoOutput: vo; audioOutput: AudioOutput { muted: ed.st.muted } playbackRate: ed.st.speed / 100 }
    Process { id: posterProc; onExited: ed.poster = "/tmp/ishell-photos-poster.png?" + Math.random() }
    function makePoster() { if (isVideo) { poster = ""; posterProc.command = ["sh", "-c", "ffmpeg -v error -y -ss " + (vp.position / 1000).toFixed(2) + " -i " + shq(path) + " -frames:v 1 /tmp/ishell-photos-poster.png"]; posterProc.running = true; } }
    Component.onCompleted: { if (isVideo) makePoster(); }
    onTabChanged: { redMode = false; if (isVideo && tab !== "video") { vp.pause(); makePoster(); } view.requestPaint(); }

    // ---- UI: top
    component Glass: Rectangle { color: ed.pill; border.width: 1; border.color: ed.pillEdge; radius: height / 2 }
    component IconBtn: Item {
        id: ib
        property string symbol: ""
        property bool on: false
        property bool enabledLook: true
        property real size: 22
        signal clicked()
        width: 46; height: 34; opacity: enabledLook ? 1 : 0.35
        Impl.IconImage { anchors.centerIn: parent; width: ib.size; height: ib.size; source: ib.symbol ? Qt.resolvedUrl("../../assets/sf/" + ib.symbol + ".svg") : ""; sourceSize: Qt.size(64, 64); color: ib.on ? ed.yellow : ed.ink }
        MouseArea { anchors.fill: parent; enabled: ib.enabledLook; onClicked: ib.clicked() }
    }
    Glass { x: 18; y: 16; width: cancelT.implicitWidth + 28; height: 34
        Text { id: cancelT; anchors.centerIn: parent; text: "Cancelar"; color: ed.ink; font.family: ed.fam; font.pixelSize: 15; font.weight: Font.DemiBold }
        MouseArea { anchors.fill: parent; onClicked: ed.edited ? discard.open = true : ed.closed() } }
    Rectangle { id: listo; x: ed.width - 18 - width; y: 16; width: listoT.implicitWidth + 30; height: 34; radius: 17; color: ed.yellow; opacity: ed.edited || ed.isVideo ? 1 : 0.4
        Text { id: listoT; anchors.centerIn: parent; text: "Listo"; color: "#000000"; font.family: ed.fam; font.pixelSize: 15; font.weight: Font.DemiBold }
        MouseArea { anchors.fill: parent; onClicked: ed.save(false) } }
    // second row
    Glass { x: 18; y: 62; width: ed.tab === "crop" ? 112 : ed.tab === "video" ? 46 : 112; height: 44; radius: 22
        visible: !(ed.tab === "video")
        Row { anchors.centerIn: parent
            IconBtn { visible: ed.tab !== "crop"; symbol: "arrow.uturn.backward"; enabledLook: ed.hi > 0; onClicked: ed.undo() }
            IconBtn { visible: ed.tab !== "crop"; symbol: "arrow.uturn.forward"; enabledLook: ed.hi < ed.hist.length - 1; onClicked: ed.redo() }
            IconBtn { visible: ed.tab === "crop"; symbol: "flip"; onClicked: ed.setSt(s => { s.flip = !s.flip; }, "Voltear", true) }
            IconBtn { visible: ed.tab === "crop"; symbol: "rotate.left"; onClicked: ed.rotate90() } } }
    Glass { x: 18; y: 62; width: 44; height: 44; radius: 22; visible: ed.tab === "video"; color: ed.st.muted ? Qt.rgba(1, 1, 1, 0.25) : ed.pill
        IconBtn { anchors.centerIn: parent; width: 44; symbol: ed.st.muted ? "speaker.slash.fill" : "speaker.wave.2.fill"; onClicked: ed.setSt(s => { s.muted = !s.muted; }, "Silenciar", true) } }
    Text { visible: ed.tab !== "crop"; anchors.horizontalCenter: parent.horizontalCenter; y: 73; text: ed.redMode ? "OJOS ROJOS" : ed.tab === "adjust" ? "AJUSTAR" : ed.tab === "filters" ? "FILTROS" : "VIDEO"; color: ed.dim; font.family: ed.fam; font.pixelSize: 15; font.weight: Font.Medium }
    Rectangle { visible: ed.tab === "crop"; anchors.horizontalCenter: parent.horizontalCenter; y: 68; width: rst.implicitWidth + 24; height: 32; radius: 6; color: ed.yellow; opacity: ed.cropEdited ? 1 : 0.4
        Text { id: rst; anchors.centerIn: parent; text: "REINICIAR"; color: "#000000"; font.family: ed.fam; font.pixelSize: 15; font.weight: Font.Medium }
        MouseArea { anchors.fill: parent; enabled: ed.cropEdited; onClicked: { ed.setSt(s => { s.angle = 0; s.persV = 0; s.persH = 0; s.rot = 0; s.flip = false; s.aspect = "orig"; s.crop = { x: 0, y: 0, w: 1, h: 1 }; }, "Reiniciar recorte", true); ed.refit(); } } }
    readonly property bool cropEdited: st.angle !== 0 || st.persV !== 0 || st.persH !== 0 || st.rot !== 0 || st.flip || st.aspect !== "orig" || st.crop.x !== 0 || st.crop.y !== 0 || st.crop.w !== 1 || st.crop.h !== 1
    Glass { id: rightPill; x: ed.width - 18 - width; y: 62; width: (ed.tab === "video" || ed.tab === "crop" || !ed.isVideo ? 112 : 46); height: 44; radius: 22
        Row { anchors.centerIn: parent
            IconBtn { visible: !ed.isVideo && ed.tab !== "crop"; symbol: "pencil.tip.crop.circle"; onClicked: ed.openMarkup() }
            IconBtn { visible: ed.tab === "crop"; symbol: "aspectratio"; on: ed.menu === "aspect"; onClicked: ed.menu = ed.menu === "aspect" ? "" : "aspect" }
            IconBtn { visible: ed.tab === "video"; symbol: "speedometer"; on: ed.st.speed !== 100; onClicked: ed.menu = ed.menu === "speed" ? "" : "speed" }
            IconBtn { symbol: "ellipsis"; onClicked: ed.menu = ed.menu === "more" ? "" : "more" } } }
    function rotate90() { setSt(s => { const c = s.crop; s.rot = (s.rot + 3) % 4; s.crop = { x: c.y, y: 1 - c.x - c.w, w: c.h, h: c.w }; s.portrait = !s.portrait; }, "Girar", true); refit(); }

    // ---- bottom tools
    // dial: horizontal ruler; value in [lo, hi]
    component Dial: Item {
        id: dl
        property real value: 0
        property real lo: -100
        property real hi: 100
        property real unit: 4                      // px per unit
        property bool active: value !== 0
        signal moved(real v)
        signal released()
        width: 520; height: 44
        Repeater {
            model: 121
            delegate: Rectangle { required property int index
                readonly property real v: Math.round(dl.value) + (index - 60)
                visible: v >= dl.lo && v <= dl.hi
                x: dl.width / 2 + (v - dl.value) * dl.unit - width / 2; y: v === 0 ? 4 : 12; width: v === 0 ? 2 : 1.4; height: v === 0 ? 36 : (v % 5 === 0 ? 24 : 16)
                radius: 1; color: v === 0 && dl.active ? ed.yellow : "white"
                opacity: Math.max(0.05, 1 - Math.abs(x - dl.width / 2) / (dl.width / 2) * 0.95) * (v === 0 ? 1 : 0.55) }
        }
        Rectangle { visible: dl.lo === 0; x: dl.width / 2 - 1; y: 4; width: 2; height: 36; radius: 1; color: dl.active ? ed.yellow : "white" }
        MouseArea { anchors.fill: parent; property real px: 0; property real v0: 0
            onPressed: m => { px = m.x; v0 = dl.value; }
            onPositionChanged: m => { if (pressed) dl.moved(Math.max(dl.lo, Math.min(dl.hi, Math.round(v0 - (m.x - px) / dl.unit)))); }
            onReleased: dl.released()
            onWheel: w => { dl.moved(Math.max(dl.lo, Math.min(dl.hi, dl.value + (w.angleDelta.y > 0 ? 1 : -1) * 3))); dl.released(); } }
    }
    // adjust icon drawn like iOS: a ring with a glyph
    component AdjIcon: Item {
        id: ai
        property string kind: ""
        property bool selected: false
        property real edited: 0                     // 0..1, yellow arc
        width: 58; height: 58
        Rectangle { anchors.fill: parent; radius: 29; color: ai.selected ? (ed.dk ? "#3a3a3c" : "#d1d1d6") : "transparent"; border.width: 1.6; border.color: ed.dk ? "#8e8e93" : "#aeaeb2" }
        Canvas {
            id: icv
            anchors.fill: parent; antialiasing: true
            property color col: ed.ink
            onColChanged: requestPaint(); onVisibleChanged: requestPaint()
            Connections { target: ai; function onEditedChanged() { icv.requestPaint(); } function onKindChanged() { icv.requestPaint(); } }
            onPaint: {
                const c = getContext("2d"); c.reset(); const w = width, h = height, m = w / 2; c.lineWidth = 1.8; c.strokeStyle = col; c.fillStyle = col; c.lineCap = "round";
                if (ai.edited > 0) { c.strokeStyle = ed.yellow; c.lineWidth = 2.6; c.beginPath(); c.arc(m, m, m - 1.5, -Math.PI / 2, -Math.PI / 2 + ai.edited * Math.PI * 2); c.stroke(); c.strokeStyle = col; c.lineWidth = 1.8; }
                const R = 11;
                const ring = () => { c.beginPath(); c.arc(m, m, R, 0, 7); c.stroke(); };
                const half = (left) => { c.beginPath(); c.arc(m, m, R, left ? Math.PI / 2 : -Math.PI / 2, left ? 3 * Math.PI / 2 : Math.PI / 2); c.closePath(); c.fill(); };
                const hatch = (x0, x1, step) => { c.save(); c.beginPath(); c.arc(m, m, R - 1, 0, 7); c.clip(); c.lineWidth = 1.2; for (let y = m - R; y < m + R; y += step) { c.beginPath(); c.moveTo(x0, y); c.lineTo(x1, y); c.stroke(); } c.restore(); };
                switch (ai.kind) {
                case "auto": c.beginPath(); c.moveTo(m - 9, m + 11); c.lineTo(m + 8, m - 6); c.lineWidth = 3.4; c.stroke(); c.lineWidth = 1.2;
                    for (const p of [[m - 9, m - 10], [m - 2, m - 14], [m + 10, m - 11]]) { c.beginPath(); c.moveTo(p[0] - 2.5, p[1]); c.lineTo(p[0] + 2.5, p[1]); c.moveTo(p[0], p[1] - 2.5); c.lineTo(p[0], p[1] + 2.5); c.stroke(); } break;
                case "exposure": ring(); c.beginPath(); c.moveTo(m - 4, m - 5); c.lineTo(m + 4, m - 5); c.moveTo(m, m - 9); c.lineTo(m, m - 1); c.moveTo(m - 4, m + 6); c.lineTo(m + 4, m + 6); c.stroke(); break;
                case "brilliance": ring(); c.beginPath(); c.arc(m, m, R - 3, Math.PI / 2, 3 * Math.PI / 2); c.arc(m, m - 1.5, 5, 3 * Math.PI / 2, Math.PI / 2, true); c.fill(); break;
                case "highlights": ring(); half(true); c.strokeStyle = ed.dk ? "#2b2b2d" : "#f2f2f7"; hatch(m - R, m, 3); c.strokeStyle = col; break;
                case "shadows": ring(); hatch(m - R, m + R, 3); half(false); break;
                case "contrast": ring(); half(true); break;
                case "brightness": c.beginPath(); c.arc(m, m, 4.6, 0, 7); c.stroke(); for (let i = 0; i < 8; i++) { const a = i * Math.PI / 4; c.beginPath(); c.moveTo(m + Math.cos(a) * 8, m + Math.sin(a) * 8); c.lineTo(m + Math.cos(a) * 11, m + Math.sin(a) * 11); c.stroke(); } break;
                case "blackpoint": c.beginPath(); c.arc(m, m, R, 0, 7); c.fill(); c.fillStyle = ed.dk ? "#2b2b2d" : "#f2f2f7"; c.beginPath(); c.arc(m, m, 3.6, 0, 7); c.fill(); c.fillStyle = col; break;
                case "saturation": for (let i = 0; i < 36; i++) { c.fillStyle = "hsl(" + (i * 10) + ",90%,55%)"; c.beginPath(); c.moveTo(m, m); c.arc(m, m, R, i * Math.PI / 18, (i + 1.2) * Math.PI / 18); c.fill(); } break;
                case "vibrance": for (let i = 0; i < 12; i++) { c.fillStyle = "hsl(" + (i * 30) + ",90%,55%)"; c.fillRect(m - R + i * 1.85, m - R, 1.5, R * 2); } c.beginPath(); c.arc(m, m, R, 0, 7); c.stroke(); break;
                case "warmth": c.strokeRect(m - 2.8, m - 12, 5.6, 17); c.beginPath(); c.arc(m, m + 8, 4.2, 0, 7); c.fill(); c.fillRect(m - 1.2, m - 4, 2.4, 11); break;
                case "tint": c.beginPath(); c.moveTo(m, m - 12); c.bezierCurveTo(m + 11, m + 1, m + 8, m + 11, m, m + 11); c.bezierCurveTo(m - 8, m + 11, m - 11, m + 1, m, m - 12); c.stroke(); c.save(); c.clip(); c.fillRect(m - 12, m + 1, 24, 12); c.restore(); break;
                case "sharpness": c.beginPath(); c.moveTo(m + 10, m - 10); c.lineTo(m + 10, m + 10); c.lineTo(m - 10, m + 10); c.closePath(); c.fill(); break;
                case "definition": c.beginPath(); c.moveTo(m + 10, m - 10); c.lineTo(m + 10, m + 10); c.lineTo(m - 10, m + 10); c.closePath(); c.stroke(); c.lineWidth = 1; for (let i = 1; i < 4; i++) { c.beginPath(); c.moveTo(m + 10, m + 10 - i * 4.5); c.lineTo(m + 10 - i * 4.5, m + 10); c.stroke(); } break;
                case "noise": ring(); c.save(); c.beginPath(); c.arc(m, m, R - 1, 0, 7); c.clip(); c.lineWidth = 1.3; for (let i = -R * 2; i < R * 2; i += 3.4) { c.beginPath(); c.moveTo(m + i - R, m + R); c.lineTo(m + i + R, m - R); c.stroke(); } c.restore(); break;
                case "vignette": c.setLineDash([1.2, 2.8]); c.lineWidth = 2; ring(); c.setLineDash([]); break;
                }
            }
        }
    }
    readonly property var toolKind: toolKeys   // icon kinds share the keys

    // ---- tab: adjust
    Item {
        id: adjustTools
        visible: ed.tab === "adjust" && !ed.redMode
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 92 }
        height: 130
        Flickable {
            id: adjRow
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top } width: Math.min(parent.width - 20, 620); height: 62; clip: true; interactive: true
            contentWidth: adjR.width + width; boundsBehavior: Flickable.StopAtBounds
            Row { id: adjR; x: adjRow.width / 2 - 29; spacing: 14
                Repeater { model: 16
                    delegate: AdjIcon { required property int index
                        kind: ed.toolKeys[index]; selected: ed.tool === index
                        edited: index === 0 ? (ed.st.adj.auto ? 1 : 0) : Math.min(1, Math.abs(ed.st.adj[ed.toolKeys[index]]) / 100)
                        MouseArea { anchors.fill: parent; onClicked: { ed.tool = index; if (index === 0) ed.runAuto(); } } } } }
            NumberAnimation { id: adjAnim; target: adjRow; property: "contentX"; duration: 280; easing.type: Easing.OutCubic }
        }
        Dial { id: adjDial; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 } visible: ed.tool !== 0
            value: ed.st.adj[ed.toolKeys[ed.tool]] || 0
            onMoved: v => ed.setSt(s => { s.adj[ed.toolKeys[ed.tool]] = v; }, "", false)
            onReleased: ed.commit("Cambiar " + ed.toolNames[ed.tool].toLowerCase()) }
        Text { visible: ed.tool === 0; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 14 } text: "Toca la varita para ajustar automáticamente"; color: ed.dim; font.family: ed.fam; font.pixelSize: 13 }
        MouseArea { x: adjRow.x; y: 0; width: 66; height: 62; enabled: false }
    }
    Connections { target: ed; function onToolChanged() { adjAnim.to = ed.tool * 72; adjAnim.restart(); } }
    function runAuto() {
        const v = autoValues(); if (!v) return;
        const on = !st.adj.auto;
        setSt(s => { s.adj.auto = on ? 1 : 0; for (const k in v) s.adj[k] = on ? v[k] : 0; }, "Automática", true);
    }
    // adjust label over the picture
    Rectangle { visible: ed.tab === "adjust" || ed.tab === "filters"; anchors.horizontalCenter: parent.horizontalCenter; y: stage.y + stage.height - 44; height: 26; width: lbl.implicitWidth + 22; radius: 8; color: ed.dk ? Qt.rgba(0.2, 0.2, 0.21, 0.82) : Qt.rgba(1, 1, 1, 0.85)
        Text { id: lbl; anchors.centerIn: parent; text: (ed.tab === "adjust" ? ed.toolNames[ed.tool] : ed.filterNames[ed.st.filt]).toUpperCase(); color: ed.dim; font.family: ed.fam; font.pixelSize: 13; font.weight: Font.Medium } }

    // ---- tab: filters
    Item {
        visible: ed.tab === "filters" && !ed.redMode
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 92 } height: 130
        ListView {
            id: fl
            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top } width: Math.min(parent.width - 20, 640); height: 82; orientation: ListView.Horizontal; spacing: 6; clip: true; model: 10
            leftMargin: width / 2 - 36; rightMargin: width / 2 - 36; boundsBehavior: Flickable.StopAtBounds
            delegate: Item { required property int index; width: 72; height: 82
                readonly property bool on: ed.st.filt === index
                Rectangle { anchors.centerIn: parent; width: on ? 72 : 64; height: width + 6; radius: 8; color: ed.dk ? "#1c1c1e" : "#e5e5ea"; clip: true; border.width: on ? 3 : 0; border.color: "white"
                    Behavior on width { NumberAnimation { duration: 160 } }
                    Canvas { id: thumbCv; anchors.fill: parent; anchors.margins: on ? 3 : 0; renderTarget: Canvas.Image
                        onImageLoaded: requestPaint()
                        Component.onCompleted: loadImage(base.source)
                        Connections { target: base; function onStatusChanged() { if (base.status === Image.Ready) thumbCv.loadImage(base.source); } }
                        onPaint: { if (!isImageLoaded(base.source)) return; const c = getContext("2d"); c.reset(); const s = Math.max(width / ed.pw, height / ed.ph);
                            c.drawImage(base.source, (width - ed.pw * s) / 2, (height - ed.ph * s) / 2, ed.pw * s, ed.ph * s);
                            if (index > 0) { const img = c.getImageData(0, 0, width, height), st2 = ed.blank(); st2.filt = index; ed.process(img, width, height, st2); c.putImageData(img, 0, 0); } } } }
                MouseArea { anchors.fill: parent; onClicked: { ed.setSt(s => { s.filt = index; s.fint = 100; }, "Cambiar filtro", true); fl.positionViewAtIndex(index, ListView.Center); } } }
        }
        Dial { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 } visible: ed.st.filt > 0; lo: 0; hi: 100; value: ed.st.fint
            onMoved: v => ed.setSt(s => { s.fint = v; }, "", false); onReleased: ed.commit("Intensidad del filtro") }
        Rectangle { visible: ed.st.filt > 0; width: 5; height: 5; radius: 2.5; color: "white"; x: parent.width / 2 - 2.5; y: 84 }
    }
    function filterTint(i) { const g = filterGrade[i]; if (g[5]) return i === 9 ? "#38000000" : i === 8 ? "#20ffffff" : "#18000000"; return Qt.rgba(Math.max(0, g[3] * 3), 0.03, Math.max(0, g[4] * 3), 0.28 * (g[0] > 1 || g[1] > 1.2 ? 1 : 0.4)); }

    // ---- tab: crop
    Item {
        visible: ed.tab === "crop" && !ed.redMode
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 92 } height: 130
        Row { id: cropBtns; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top } spacing: 16
            Repeater { model: ["straighten", "vertical", "horizontal"]
                delegate: Item { required property string modelData; required property int index; width: 52; height: 52
                    readonly property bool sel: ed.cropTool === index
                    Rectangle { anchors.fill: parent; radius: 26; color: sel ? (ed.dk ? "#3a3a3c" : "#d1d1d6") : "transparent"; border.width: 1.6; border.color: ed.dk ? "#8e8e93" : "#aeaeb2"; opacity: index === 0 || true ? 1 : 0.4 }
                    Rectangle { visible: ed.cropVal(index) !== 0; anchors.centerIn: parent; width: 38; height: 38; radius: 19; color: "transparent"; border.width: 2; border.color: ed.yellow
                        Text { anchors.centerIn: parent; text: ed.cropVal(index); color: ed.yellow; font.family: ed.fam; font.pixelSize: 15; font.weight: Font.DemiBold } }
                    Canvas { anchors.fill: parent; visible: ed.cropVal(index) === 0
                        onPaint: { const c = getContext("2d"); c.reset(); const m = 26; c.lineWidth = 1.8; c.strokeStyle = "white"; c.fillStyle = "white"; c.lineCap = "round";
                            if (index === 0) { c.beginPath(); c.ellipse(m - 10, m - 4, 20, 8); c.fill(); c.beginPath(); c.moveTo(m - 14, m); c.lineTo(m + 14, m); c.stroke(); c.beginPath(); c.moveTo(m, m - 12); c.lineTo(m, m - 8); c.moveTo(m, m + 8); c.lineTo(m, m + 12); c.stroke(); }
                            else { const v = index === 1; c.beginPath(); if (v) { c.moveTo(m - 9, m - 11); c.lineTo(m + 9, m - 11); c.lineTo(m + 14, m + 11); c.lineTo(m - 14, m + 11); } else { c.moveTo(m - 11, m - 9); c.lineTo(m - 11, m + 9); c.lineTo(m + 11, m + 14); c.lineTo(m + 11, m - 14); } c.closePath(); c.fill(); } } }
                    MouseArea { anchors.fill: parent; onClicked: ed.cropTool = index } } } }
        Dial { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 6 } lo: ed.cropTool === 0 ? -45 : -30; hi: ed.cropTool === 0 ? 45 : 30; unit: 8
            value: ed.cropTool === 0 ? ed.st.angle : ed.cropTool === 1 ? ed.st.persV * 100 : ed.st.persH * 100
            onMoved: v => { ed.animView = false; ed.setSt(s => { if (ed.cropTool === 0) s.angle = v; else if (ed.cropTool === 1) { s.persV = v / 100; s.persH = 0; } else { s.persH = v / 100; s.persV = 0; } }, "", false); }
            onReleased: { ed.commit(ed.cropTool === 0 ? "Enderezar" : "Perspectiva"); ed.refit(); ed.animView = true; } }
    }
    property int cropTool: 0
    function cropVal(i) { return i === 0 ? Math.round(st.angle) : Math.round((i === 1 ? st.persV : st.persH) * 100); }
    Rectangle { visible: ed.tab === "crop" && ed.st.aspect !== "free" && ed.st.aspect !== "orig"; anchors.horizontalCenter: parent.horizontalCenter; y: stage.y + 8; height: 26; width: pl.implicitWidth + 22; radius: 8; color: ed.dk ? Qt.rgba(0.2, 0.2, 0.21, 0.82) : Qt.rgba(1, 1, 1, 0.85)
        Text { id: pl; anchors.centerIn: parent; text: "PROPORCIÓN BLOQUEADA"; color: ed.dim; font.family: ed.fam; font.pixelSize: 13; font.weight: Font.Medium } }

    // ---- tab: video (trim)
    Item {
        id: vtools
        visible: ed.tab === "video"
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: 92 } height: 110
        Rectangle { x: 28; y: 18; width: 44; height: 44; radius: 22; color: ed.pill
            Text { anchors.centerIn: parent; text: vp.playbackState === MediaPlayer.PlayingState ? "⏸" : "▶"; color: ed.ink; font.pixelSize: 16 }
            MouseArea { anchors.fill: parent; onClicked: { if (vp.playbackState === MediaPlayer.PlayingState) vp.pause(); else { if (vp.position < ed.st.t0 * vp.duration || vp.position >= ed.st.t1 * vp.duration - 30) vp.position = ed.st.t0 * vp.duration; vp.play(); } } } }
        Item { id: trim; x: 84; y: 14; width: parent.width - 84 - 28; height: 52
            Rectangle { anchors.fill: parent; radius: 6; color: ed.pill
                Row { anchors.fill: parent; Repeater { model: 14; delegate: Rectangle { width: trim.width / 14; height: trim.height; color: Qt.hsla(0, 0, 0.18 + (index % 3) * 0.04, 1); border.width: 0 } } } }
            Rectangle { x: 0; width: ed.st.t0 * trim.width; height: parent.height; color: "#aa000000"; radius: 6 }
            Rectangle { x: ed.st.t1 * trim.width; width: trim.width - x; height: parent.height; color: "#aa000000"; radius: 6 }
            Rectangle { x: ed.st.t0 * trim.width; width: (ed.st.t1 - ed.st.t0) * trim.width; height: parent.height; color: "transparent"; border.width: 3; border.color: ed.yellow; radius: 6 }
            Repeater { model: 2
                delegate: Rectangle { required property int index; x: (index === 0 ? ed.st.t0 : ed.st.t1) * trim.width - (index === 0 ? 0 : 12); width: 12; height: parent.height; radius: 6; color: ed.yellow
                    Rectangle { anchors.centerIn: parent; width: 3; height: 18; radius: 1.5; color: "#000"; opacity: 0.7 }
                    MouseArea { anchors { fill: parent; leftMargin: -8; rightMargin: -8 }
                        onPositionChanged: m => { if (!pressed) return; const p = Math.max(0, Math.min(1, mapToItem(trim, m.x, 0).x / trim.width));
                            ed.setSt(s => { if (index === 0) s.t0 = Math.min(p, s.t1 - 0.03); else s.t1 = Math.max(p, s.t0 + 0.03); }, "", false); vp.pause(); vp.position = (index === 0 ? ed.st.t0 : ed.st.t1) * vp.duration; }
                        onReleased: ed.commit("Recortar vídeo") } } }
            Rectangle { x: (vp.duration ? vp.position / vp.duration : 0) * trim.width - 1.5; y: -4; width: 3; height: parent.height + 8; radius: 1.5; color: "white" }
        }
        Text { x: 84; y: 74; text: (vp.position / 1000).toFixed(1) + " s / " + (vp.duration / 1000).toFixed(1) + " s"; color: ed.dim; font.family: ed.fam; font.pixelSize: 13 }
    }

    // ---- tab bar (segmented, centred)
    Glass { id: tabbar; anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 22 } height: 58; radius: 29
        width: tabsRow.width + 22
        Row { id: tabsRow; anchors.centerIn: parent; spacing: 6
            Repeater {
                model: ed.isVideo ? ["video", "adjust", "filters", "crop"] : ["adjust", "filters", "crop"]
                delegate: Item { required property string modelData; width: 64; height: 50
                    readonly property bool on: ed.tab === modelData
                    Canvas { visible: on; x: 26; y: 0; width: 12; height: 8; onPaint: { const c = getContext("2d"); c.reset(); c.fillStyle = "#ffd60a"; c.beginPath(); c.moveTo(1, 1); c.lineTo(11, 1); c.lineTo(6, 7); c.closePath(); c.fill(); } }
                    Canvas { x: 20; y: 8; width: 24; height: 22; opacity: on ? 1 : 0.45
                        onPaint: { const c = getContext("2d"); c.reset(); c.strokeStyle = ed.ink; c.fillStyle = ed.ink; c.lineWidth = 1.8; c.lineCap = "round";
                            if (modelData === "video") { c.fillRect(1, 5, 15, 12); c.beginPath(); c.moveTo(17, 9); c.lineTo(23, 6); c.lineTo(23, 16); c.lineTo(17, 13); c.closePath(); c.fill(); }
                            else if (modelData === "adjust") { c.beginPath(); c.arc(12, 11, 9, 0, 7); c.stroke(); c.beginPath(); c.moveTo(12, 11); c.lineTo(17, 5); c.stroke(); for (let i = 0; i < 6; i++) { const a = Math.PI * (0.65 + i * 0.14); c.beginPath(); c.moveTo(12 + Math.cos(a) * 6, 11 + Math.sin(a) * 6); c.lineTo(12 + Math.cos(a) * 8, 11 + Math.sin(a) * 8); c.stroke(); } }
                            else if (modelData === "filters") { c.beginPath(); c.arc(12, 8, 5.5, 0, 7); c.stroke(); c.beginPath(); c.arc(7.5, 14.5, 5.5, 0, 7); c.stroke(); c.beginPath(); c.arc(16.5, 14.5, 5.5, 0, 7); c.stroke(); }
                            else { c.beginPath(); c.moveTo(7, 2); c.lineTo(7, 17); c.lineTo(22, 17); c.moveTo(2, 7); c.lineTo(17, 7); c.lineTo(17, 22); c.stroke(); c.beginPath(); c.arc(15, 3, 4, 3.2, 5.4); c.stroke(); } } }
                    Text { anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 2 } text: modelData === "video" ? "Video" : modelData === "adjust" ? "Ajustar" : modelData === "filters" ? "Filtros" : "Recortar"; color: on ? ed.ink : ed.dim; font.family: ed.fam; font.pixelSize: 12 }
                    MouseArea { anchors.fill: parent; onClicked: { ed.tab = modelData; ed.menu = ""; ed.refit(); } } } } }
    }

    Rectangle { visible: ed.redMode; z: 15; anchors.horizontalCenter: parent.horizontalCenter; y: ed.height - 118; height: 30; width: rh.implicitWidth + 28; radius: 6; color: ed.dk ? "#e62c2c2e" : "#e6ffffff"
        Text { id: rh; anchors.centerIn: parent; text: "Toca cada ojo rojo"; color: ed.ink; font.family: ed.fam; font.pixelSize: 14 } }
    // ---- menus (glass popovers)
    MouseArea { anchors.fill: parent; visible: ed.menu !== ""; z: 20; onClicked: ed.menu = "" }
    component MRow: Item {
        id: mr
        property string label: ""
        property string sub: ""
        property string symbol: ""
        property bool check: false
        property bool chevron: false
        property bool off: false
        signal clicked()
        width: parent ? parent.width : 260; height: sub ? 56 : 46; opacity: off ? 0.4 : 1
        Impl.IconImage { x: 16; anchors.verticalCenter: parent.verticalCenter; visible: mr.symbol !== ""; width: 20; height: 20; source: mr.symbol ? Qt.resolvedUrl("../../assets/sf/" + mr.symbol + ".svg") : ""; sourceSize: Qt.size(60, 60); color: ed.ink }
        Text { x: mr.symbol ? 52 : 40; anchors.verticalCenter: parent.verticalCenter; text: mr.check ? "✓" : ""; visible: !mr.symbol; color: ed.ink; font.pixelSize: 15; Component.onCompleted: x = 14 }
        Column { x: mr.symbol ? 52 : 40; anchors.verticalCenter: parent.verticalCenter
            Text { text: mr.label; color: ed.ink; font.family: ed.fam; font.pixelSize: 16 }
            Text { visible: mr.sub !== ""; text: mr.sub; color: ed.dim; font.family: ed.fam; font.pixelSize: 12 } }
        Text { visible: mr.chevron; anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } text: "›"; color: ed.dim; font.pixelSize: 22 }
        MouseArea { anchors.fill: parent; enabled: !mr.off; onClicked: mr.clicked() }
    }
    component Pop: Rectangle {
        radius: 22; color: ed.dk ? Qt.rgba(0.17, 0.17, 0.18, 0.97) : Qt.rgba(0.97, 0.97, 0.98, 0.97); border.width: 1; border.color: ed.pillEdge; z: 21
        scale: visible ? 1 : 0.85; opacity: visible ? 1 : 0; transformOrigin: Item.TopRight
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutBack; easing.overshoot: 1.1 } }
        Behavior on opacity { NumberAnimation { duration: 160 } }
    }
    Pop { id: morePop; visible: ed.menu === "more" || ed.menu === "look"; anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 112 } width: 270; height: moreCol.implicitHeight
        Column { id: moreCol; width: parent.width
            MRow { symbol: "doc.on.doc"; label: "Copiar ediciones"; off: !ed.edited; visible: ed.menu === "more"; onClicked: { PhotoStyle.copiedEdits = JSON.stringify(ed.st); ed.menu = ""; ed.flash("Ediciones copiadas"); } }
            MRow { symbol: "doc.on.clipboard"; label: "Pegar ediciones"; off: !PhotoStyle.copiedEdits; visible: ed.menu === "more"; onClicked: { ed.pasteEdits(); ed.menu = ""; } }
            MRow { symbol: "plus.square.on.square"; label: "Guardar como duplicada"; visible: ed.menu === "more"; onClicked: { ed.menu = ""; ed.save(true); } }
            MRow { symbol: "circle.lefthalf.filled"; label: "Aspecto"; chevron: ed.menu === "more"; visible: ed.menu === "more"; onClicked: ed.menu = "look" }
            Column { visible: ed.menu === "look"; width: parent.width
                MRow { label: "Aspecto"; symbol: "circle.lefthalf.filled"; onClicked: ed.menu = "more" }
                MRow { label: "Sistema"; check: ed.look === "system"; onClicked: { ed.look = "system"; ed.menu = ""; } }
                MRow { label: "Obscuro"; check: ed.look === "dark"; onClicked: { ed.look = "dark"; ed.menu = ""; } }
                MRow { label: "Claro"; check: ed.look === "light"; onClicked: { ed.look = "light"; ed.menu = ""; } } }
            MRow { symbol: "arrow.uturn.backward"; label: ed.hi > 0 ? "Deshacer" : "Deshacer"; sub: ed.hi > 0 ? (ed.histLabel[ed.hi] || "") : ""; off: ed.hi === 0; visible: ed.menu === "more"; onClicked: { ed.undo(); ed.menu = ""; } }
            MRow { symbol: "arrow.uturn.forward"; label: "Rehacer"; sub: ed.hi < ed.hist.length - 1 ? (ed.histLabel[ed.hi + 1] || "") : ""; off: ed.hi >= ed.hist.length - 1; visible: ed.menu === "more"; onClicked: { ed.redo(); ed.menu = ""; } }
            MRow { symbol: "photo"; label: "Guardar fotograma de video como foto"; visible: ed.menu === "more" && ed.isVideo; onClicked: { ed.menu = ""; ed.saveFrame(); } }
            MRow { symbol: "eye"; label: ed.redMode ? "Terminar ojo rojo" : "Ojo rojo"; visible: ed.menu === "more" && !ed.isVideo; onClicked: { ed.menu = ""; ed.redMode = !ed.redMode; } } } }
    Pop { id: aspectPop; visible: ed.menu === "aspect"; anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 112 } width: 270; height: aspCol.implicitHeight
        Column { id: aspCol; width: parent.width
            Repeater { model: ed.aspects; delegate: MRow { required property var modelData; label: modelData.t; check: ed.st.aspect === modelData.id; onClicked: { ed.applyAspect(modelData.id); ed.menu = ""; } } }
            MRow { label: ed.st.portrait ? "Vertical → Horizontal" : "Horizontal → Vertical"; onClicked: { ed.setSt(s => { s.portrait = !s.portrait; }, "Orientación", true); ed.applyAspect(ed.st.aspect); ed.menu = ""; } } } }
    Pop { id: speedPop; visible: ed.menu === "speed"; anchors { right: parent.right; rightMargin: 18; top: parent.top; topMargin: 112 } width: 250; height: spCol.implicitHeight
        Column { id: spCol; width: parent.width
            Text { x: 16; height: 38; verticalAlignment: Text.AlignVCenter; text: "Velocidad de reproducción"; color: ed.dim; font.family: ed.fam; font.pixelSize: 13 }
            MRow { label: "100%"; sub: "50 fps"; check: ed.st.speed === 100; onClicked: { ed.setSt(s => { s.speed = 100; }, "Cambiar velocidad de reproducción", true); ed.menu = ""; } }
            MRow { label: "50%"; sub: "25 fps"; check: ed.st.speed === 50; onClicked: { ed.setSt(s => { s.speed = 50; }, "Cambiar velocidad de reproducción", true); ed.menu = ""; } } } }
    function pasteEdits() { if (!PhotoStyle.copiedEdits) return; const c = JSON.parse(PhotoStyle.copiedEdits); const keep = { crop: st.crop, rot: st.rot, angle: st.angle, flip: st.flip, aspect: st.aspect, portrait: st.portrait };
        setSt(s => { s.adj = c.adj; s.filt = c.filt; s.fint = c.fint; if (c.speed !== undefined) s.speed = c.speed; }, "Pegar ediciones", true); flash("Ediciones pegadas"); }

    // discard confirmation
    Item { id: discard; property bool open: false; visible: open; anchors.fill: parent; z: 40
        Rectangle { anchors.fill: parent; color: "#80000000"; MouseArea { anchors.fill: parent; onClicked: discard.open = false } }
        Rectangle { anchors.centerIn: parent; width: 300; height: 150; radius: 24; color: ed.dk ? "#2c2c2e" : "#ffffff"
            Text { x: 20; y: 20; width: 260; text: "¿Descartar los cambios?"; color: ed.ink; font.family: ed.fam; font.pixelSize: 17; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter }
            Rectangle { x: 20; y: 66; width: 260; height: 38; radius: 19; color: "#ff453a"; Text { anchors.centerIn: parent; text: "Descartar cambios"; color: "white"; font.family: ed.fam; font.pixelSize: 15; font.weight: Font.DemiBold } MouseArea { anchors.fill: parent; onClicked: { discard.open = false; ed.closed(); } } }
            Rectangle { x: 20; y: 110; width: 260; height: 30; radius: 15; color: "transparent"; Text { anchors.centerIn: parent; text: "Seguir editando"; color: "#0a84ff"; font.family: ed.fam; font.pixelSize: 15 } MouseArea { anchors.fill: parent; onClicked: discard.open = false } } } }

    // toast
    Rectangle { visible: ed.toast !== ""; z: 50; anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 130 } width: tst.implicitWidth + 36; height: 36; radius: 18; color: ed.dk ? "#e62c2c2e" : "#e6ffffff"; border.width: 1; border.color: ed.pillEdge
        Text { id: tst; anchors.centerIn: parent; text: ed.toast; color: ed.ink; font.family: ed.fam; font.pixelSize: 14 } }

    // "Marcado": bake the edits into a PNG, open the markup editor on it; its check replaces the base picture
    function renderTo(out, cb) { exportCb = cb; pendingOut = out; pendingDup = true; full.requestPaint(); }
    function openMarkup() { markN++; const out = "/tmp/ishell-photo-mark-" + markN + ".png"; renderTo(out, f => { markupFile = f; markupOpen = true; }); }
    Loader { anchors.fill: parent; z: 60; active: ed.markupOpen
        sourceComponent: Item {
            Rectangle { anchors.fill: parent; color: "#000000" }
            ShotEditor { anchors.fill: parent; file: ed.markupFile; startMarkup: true; embedded: true
                onClosed: ed.markupOpen = false
                onApplied: { ed.marked = ed.markupFile; ed.markupOpen = false; ed.st = ed.blank(); ed.hist = [JSON.stringify(ed.st)]; ed.histLabel = ["Original"]; ed.hi = 0; ed.refit(); ed.reprocess(); }
            }
        } }
    // ---- save: full-resolution export. Images through a Canvas at source size, videos through ffmpeg.
    property string pendingOut: ""
    property bool pendingDup: false
    function origDir() { return Quickshell.env("HOME") + "/.local/share/ishell/photos-originals"; }
    function outPath(dup) {
        const i = path.lastIndexOf("."), base2 = i > 0 ? path.substring(0, i) : path, ext = i > 0 ? path.substring(i) : "";
        if (!dup) return path;
        let n = 1; return base2 + " copia" + ext;
    }
    function save(dup) {
        if (isVideo) { saveVideo(dup); return; }
        if (!edited) { closed(); return; }
        pendingOut = outPath(dup); pendingDup = dup; full.requestPaint();
    }
    function exportDims() {   // output size at source resolution
        const s = 1 / pk, w = st.crop.w * wk * s, h = st.crop.h * hk * s; return { w: Math.max(1, Math.round(w)), h: Math.max(1, Math.round(h)), s: s };
    }
    Canvas {
        id: full
        opacity: 0.001; z: -10; renderTarget: Canvas.Image; renderStrategy: Canvas.Immediate
        width: ed.exportDims().w; height: ed.exportDims().h
        onImageLoaded: {}
        onPaint: {
            if (!ed.pendingOut) return;
            const c = getContext("2d"); c.reset(); const e = ed.exportDims(), z = ed.coverScale(ed.st.angle, ed.wk, ed.hk) * ed.persCover(ed.st);
            const sw2 = ed.sw, sh3 = ed.sh2, Wk = ed.odd ? sh3 : sw2, Hk = ed.odd ? sw2 : sh3;
            c.translate(0, 0); c.translate(-ed.st.crop.x * Wk, -ed.st.crop.y * Hk); c.translate(Wk / 2, Hk / 2); c.rotate(ed.st.angle * Math.PI / 180); c.scale(z, z); c.scale(ed.st.flip ? -1 : 1, 1);
            c.rotate(ed.st.rot * Math.PI / 2); c.translate(-sw2 / 2, -sh3 / 2); ed.drawSrc(c, base.source, sw2, sh3);
            c.setTransform(1, 0, 0, 1, 0, 0);
            const img = c.getImageData(0, 0, e.w, e.h); ed.process(img, e.w, e.h, ed.st, ed.st.redeye.map(q => ed.toCanvas(q, 'export')));  c.putImageData(img, 0, 0, 0, 0, e.w, e.h);
        }
        onPainted: { if (ed.pendingOut) { ed.finishOut = ed.pendingOut; ed.finishDup = ed.pendingDup; ed.pendingOut = ""; finishTimer.start(); } }
    }
    property string finishOut: ""
    property bool finishDup: false
    Timer { id: finishTimer; interval: 80
        onTriggered: {
            const out = ed.finishOut, dup = ed.finishDup;
            if (ed.exportCb) { const cb = ed.exportCb; ed.exportCb = null; if (full.save(out)) cb(out); else ed.flash("No se pudo preparar el marcado"); return; }
            const tmp = "/tmp/ishell-photo-edit" + out.substring(out.lastIndexOf("."));
            if (!full.save(tmp)) { ed.flash("No se pudo guardar"); return; }
            if (!dup) ed.run("mkdir -p " + ed.shq(ed.origDir()) + " && [ -e " + ed.shq(ed.origDir() + "/" + ed.path.split("/").pop()) + " ] || cp -p " + ed.shq(ed.path) + " " + ed.shq(ed.origDir() + "/" + ed.path.split("/").pop()));
            copyProc.target = out; copyProc.command = ["sh", "-c", "sleep 0.3; mv -f " + ed.shq(tmp) + " " + ed.shq(out)]; copyProc.running = true;
        }
    }
    Process { id: copyProc; property string target: ""; onExited: { ed.saved(target); ed.closed(); } }

    // video export: ffmpeg filter chain mirroring the pixel controls
    function vfChain() {
        const a = st.adj, f = [], g = filterGrade[st.filt], fi = st.fint / 100;
        const crop = st.crop; let tr = [];
        for (let i = 0; i < st.rot; i++) tr.push("transpose=2");
        if (st.flip) tr.push("hflip");
        f.push(...tr);
        if (Math.abs(st.angle) > 0.01) f.push("rotate=" + (st.angle * Math.PI / 180).toFixed(5) + ":ow=iw:oh=ih:c=black");
        if (crop.w < 0.999 || crop.h < 0.999 || crop.x > 0 || crop.y > 0) f.push("crop=iw*" + crop.w.toFixed(4) + ":ih*" + crop.h.toFixed(4) + ":iw*" + crop.x.toFixed(4) + ":ih*" + crop.y.toFixed(4));
        const br = a.brightness / 100 * 0.18 + a.exposure / 100 * 0.2, ct = 1 + a.contrast / 100 * 0.7, sat = Math.max(0, (1 + a.saturation / 100) * (1 + a.vibrance / 200) * (1 + (g[0] - 1) * fi));
        const ctf = ct * (1 + (g[1] - 1) * fi);
        if (br || ctf !== 1 || sat !== 1) f.push("eq=brightness=" + br.toFixed(3) + ":contrast=" + ctf.toFixed(3) + ":saturation=" + sat.toFixed(3) + ":gamma=" + Math.max(0.1, 1 / (g[2] * fi + (1 - fi))).toFixed(3));
        if (a.warmth || a.tint || g[3] || g[4]) f.push("colorbalance=rm=" + (a.warmth / 100 * 0.3 + g[3] * fi * 2).toFixed(3) + ":bm=" + (-a.warmth / 100 * 0.3 + g[4] * fi * 2).toFixed(3) + ":gm=" + (-a.tint / 100 * 0.3).toFixed(3));
        if (g[5] && fi > 0) f.push("hue=s=" + (1 - fi).toFixed(3));
        if (a.sharpness > 0) f.push("unsharp=5:5:" + (a.sharpness / 100 * 1.5).toFixed(2)); else if (a.sharpness < 0) f.push("gblur=sigma=" + (-a.sharpness / 100 * 2).toFixed(2));
        if (a.noise > 0) f.push("hqdn3d=" + (a.noise / 100 * 6).toFixed(1));
        if (a.vignette > 0) f.push("vignette=angle=" + (a.vignette / 100 * 0.9).toFixed(2));
        return f.join(",");
    }
    function saveVideo(dup) {
        const out = outPath(dup), tmp = "/tmp/ishell-photo-edit" + out.substring(out.lastIndexOf(".")), d = vp.duration / 1000;
        const ss = (st.t0 * d).toFixed(3), to = (st.t1 * d).toFixed(3), vf = vfChain(), sp = st.speed / 100;
        const filt = [vf, sp !== 1 ? "setpts=" + (1 / sp).toFixed(2) + "*PTS" : ""].filter(x => x).join(",");
        const cmd = "ffmpeg -v error -y -ss " + ss + " -to " + to + " -i " + shq(path) + (filt ? " -vf " + shq(filt) : "") + (st.muted ? " -an" : (sp !== 1 ? " -af atempo=" + sp : "")) + " -c:v libx264 -preset veryfast -crf 18 -c:a aac " + shq(tmp);
        const keep = dup ? "" : "mkdir -p " + shq(origDir()) + " && [ -e " + shq(origDir() + "/" + path.split("/").pop()) + " ] || cp -p " + shq(path) + " " + shq(origDir() + "/" + path.split("/").pop()) + "; ";
        flash("Guardando…"); copyProc.target = out; copyProc.command = ["sh", "-c", keep + cmd + " && mv -f " + shq(tmp) + " " + shq(out)]; copyProc.running = true;
    }
    function saveFrame() { const out = path.replace(/\.[^.]+$/, "") + " fotograma.png"; run("ffmpeg -v error -y -ss " + (vp.position / 1000).toFixed(2) + " -i " + shq(path) + " -frames:v 1 " + shq(out)); flash("Fotograma guardado como foto"); }
}
