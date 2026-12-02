pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The user's folders as the system names them (~/.config/user-dirs.dirs: Escritorio, Documentos, Descargas, Imágenes...), so the
// apps list those first and never the English names. Read once, synchronously, when the app starts.
QtObject {
    id: d
    readonly property string home: Quickshell.env("HOME")
    property var map: ({})
    property FileView file: FileView { path: d.home + "/.config/user-dirs.dirs"; blockLoading: true }
    Component.onCompleted: {
        const m = ({});
        let t = "";
        try { t = file.text(); } catch (e) {}
        for (const line of t.split("\n")) {
            const r = /^\s*XDG_([A-Z]+)_DIR="?([^"]*)"?\s*$/.exec(line);
            if (r) m[r[1]] = r[2].replace(/^\$HOME/, d.home);
        }
        map = m;
    }
    function dir(key, fallback) { return map[key] || (home + "/" + fallback); }
    readonly property string desktop: dir("DESKTOP", "Desktop")
    readonly property string documents: dir("DOCUMENTS", "Documents")
    readonly property string downloads: dir("DOWNLOAD", "Downloads")
    readonly property string pictures: dir("PICTURES", "Pictures")
    readonly property string videos: dir("VIDEOS", "Videos")
    readonly property string music: dir("MUSIC", "Music")
    function nameOf(p) { return p.substring(p.lastIndexOf("/") + 1); }
}
