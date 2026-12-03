.pragma library

// Same helpers as src/lib/format.ts of the Svelte version, in Spanish.
const MONTHS = ["enero", "febrero", "marzo", "abril", "mayo", "junio", "julio", "agosto", "septiembre", "octubre", "noviembre", "diciembre"];

function size(b) {
    if (b < 1024) return b + " B";
    if (b < 1048576) return Math.round(b / 1024) + " KB";
    if (b < 1073741824) return (b / 1048576).toFixed(b < 10485760 ? 1 : 0) + " MB";
    return (b / 1073741824).toFixed(2) + " GB";
}

function plural(n, one, many) { return n + " " + (n === 1 ? one : many); }

function ago(ts, now) {
    const s = Math.max(0, (now || Date.now() / 1000) - ts);
    if (s < 45) return "ahora";
    if (s < 3600) { const n = Math.max(1, Math.round(s / 60)); return "hace " + plural(n, "minuto", "minutos"); }
    if (s < 86400) { const n = Math.round(s / 3600); return "hace " + plural(n, "hora", "horas"); }
    const d = Math.round(s / 86400);
    return d === 1 ? "ayer" : "hace " + d + " días";
}

function dayLabel(ts, now) {
    const d = new Date(ts * 1000), t = new Date(now || Date.now());
    const start = x => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime();
    const diff = Math.round((start(t) - start(d)) / 86400000);
    if (diff <= 0) return "Hoy";
    if (diff === 1) return "Ayer";
    return d.getDate() + " de " + MONTHS[d.getMonth()];
}

function deviceKind(d) {
    const t = (d.type || "").toLowerCase();
    if (t === "mobile") return "phone";
    if (t === "desktop") return "desktop";
    if (t === "web") return "web";
    if (t === "headless" || t === "server") return "other";
    return /ipad|tablet/i.test(d.model || "") ? "tablet" : "other";
}

function bucket(f) {
    return f.kind === "image" || f.kind === "video" ? "media" : (f.kind === "doc" || f.kind === "pdf" || f.kind === "code" ? "docs" : "other");
}
