pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The plugins found in <iShell>/plugins/<id>/plugin.json. Used by the shell (to load the enabled ones) and by
// System Settings (to list them). A plugin is a folder with a manifest and a QML entry file; it never loads
// unless the user turns it on (settings.json: plugins.<id>.enabled).
//
// plugin.json: { "id", "name", "description", "version", "entry": "Plugin.qml", "options": [
//   { "key", "label", "type": "toggle|select|slider", "def", "choices": [{value,label}], "from","to","step","unit", "group" } ],
//   "wallpapers": [ { "id", "name", "file": "wallpapers/x.jpg", "qml": "Live.qml" } ] }   (optional; listed in Settings > Wallpaper > Plugin. A plain
//   entry is a picture. With "qml" it is a live wallpaper: that QML (an Item, with a `screenName` property) is drawn by modules/Wallpaper.qml
//   and "file" is only its preview. The wallpaper source is the path of the picture, or "plugin:<id>:<wallpaper id>" for a live one.)
Singleton {
    id: root
    property var manifests: []

    readonly property var idRe: /^[a-z0-9][a-z0-9-]*$/
    readonly property var fileRe: /^[A-Za-z0-9_]+\.qml$/

    // wallpapers brought by the plugins that are turned on: [{ plugin, pluginName, name, path (picture/preview), live, source, qml }]
    // (a live wallpaper only counts while its plugin is on; wallpaperFor() finds one by its source)
    readonly property var wallpapers: {
        const out = [];
        for (const m of manifests) {
            if (Settings.plugin(m.id, "enabled", false) !== true || !Array.isArray(m.wallpapers)) continue;
            for (const w of m.wallpapers) {
                if (!w || typeof w.file !== "string" || !/^[A-Za-z0-9_][A-Za-z0-9_.\/-]*$/.test(w.file) || w.file.indexOf("..") >= 0) continue;
                const live = typeof w.qml === "string" && root.fileRe.test(w.qml) && typeof w.id === "string" && root.idRe.test(w.id);
                const path = Quickshell.shellPath("plugins/" + m.id + "/" + w.file);
                out.push({ plugin: m.id, pluginName: m.name || m.id, name: String(w.name || w.id || w.file), path: path, live: live,
                           source: live ? "plugin:" + m.id + ":" + w.id : path,
                           qml: live ? Quickshell.shellPath("plugins/" + m.id + "/" + w.qml) : "" });
            }
        }
        return out;
    }

    function wallpaperFor(src) {
        for (const w of wallpapers) if (w.live && w.source === src) return w;
        return null;
    }

    function reload() { lister.running = false; lister.running = true; }

    Process {
        id: lister
        running: true
        command: ["sh", "-c", "for f in \"$0\"/plugins/*/plugin.json; do [ -f \"$f\" ] && cat \"$f\" && printf '\\n@@@\\n'; done", Quickshell.shellPath("")]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [];
                for (const chunk of text.split("@@@")) {
                    if (chunk.trim() === "") continue;
                    try {
                        const m = JSON.parse(chunk);
                        if (typeof m.id === "string" && root.idRe.test(m.id) && typeof m.entry === "string" && root.fileRe.test(m.entry))
                            out.push(m);
                    } catch (e) { console.warn("plugin manifest: " + e); }
                }
                out.sort((a, b) => (a.name || a.id).localeCompare(b.name || b.id));
                root.manifests = out;
            }
        }
    }
}
