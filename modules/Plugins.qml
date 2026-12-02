import QtQuick
import Quickshell
import "../"

// Loads the plugins the user has turned on (Settings > Plugins) and unloads them when turned off.
// Nothing from plugins/ runs by default. A plugin's QML runs with the shell's own rights, so only enable ones you trust.
Scope {
    id: mgr
    property var live: ({})

    function sync() {
        for (const m of PluginList.manifests) {
            const want = Settings.plugin(m.id, "enabled", false) === true;
            const have = live[m.id] !== undefined;
            if (want && !have) {
                const c = Qt.createComponent(Qt.resolvedUrl("../plugins/" + m.id + "/" + m.entry));
                if (c.status === Component.Ready) {
                    const o = c.createObject(mgr, { pluginId: m.id });
                    if (o) { live[m.id] = o; console.info("plugin loaded: " + m.id); }
                } else console.warn("plugin " + m.id + ": " + c.errorString());
            } else if (!want && have) {
                if (typeof live[m.id].unload === "function") live[m.id].unload();
                live[m.id].destroy();
                delete live[m.id];
            }
        }
        // a plugin that was deleted from disk
        for (const id of Object.keys(live))
            if (!PluginList.manifests.some(m => m.id === id)) { live[id].destroy(); delete live[id]; }
    }
    Connections { target: PluginList; function onManifestsChanged() { mgr.sync(); } }
    Connections { target: Settings; function onDataChanged() { mgr.sync(); } }
    Component.onCompleted: sync()
}
