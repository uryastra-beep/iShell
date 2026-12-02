pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Options of the macOS Dock ("macDock") and the Dynamic Island ("island"), which live in
// ~/.config/ishell/desktop.json. Read live; written through scripts/srp-setting.py
// (file lock + atomic replace). Writes are batched so dragging a slider does not spawn a process per pixel.
Singleton {
    id: root
    property var data: ({})
    property var pending: ({})

    function get(section, key, def) {
        const s = data[section];
        return s && s[key] !== undefined ? s[key] : def;
    }
    function set(section, key, value) {
        const next = JSON.parse(JSON.stringify(data));
        if (!next[section]) next[section] = {};
        next[section][key] = value;
        data = next;
        const p = pending;
        p[section + "\u0000" + key] = value;
        pending = p;
        flush.restart();
    }

    Timer {
        id: flush
        interval: 120
        onTriggered: {
            for (const k of Object.keys(root.pending)) {
                const [section, key] = k.split("\u0000");
                Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/srp-setting.py"), section, key, JSON.stringify(root.pending[k])]);
            }
            root.pending = ({});
        }
    }

    FileView {
        path: Quickshell.env("HOME") + "/.config/ishell/desktop.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.data = JSON.parse(text()); } catch (e) {} }
    }
}
