pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Notifications

// The notification daemon (org.freedesktop.Notifications), like macOS:
//   - a new notification shows as a banner at the top right (modules/NotificationBanners.qml)
//     for Settings.notifSeconds; critical ones stay until you close them (an "alert")
//   - every notification also lands in Notification Center (modules/menus/NotificationCenter.qml),
//     grouped by app, until you clear it
//   - Do Not Disturb keeps banners and sounds away; notifications still reach Notification Center
//   - "island" style hands the banner to ishell-island instead (its events file)
// Only the shell process uses this singleton: the settings app must not, or it would start a second server.
Singleton {
    id: root

    // entries, newest first: { key, app, icon, image, summary, body, time, urgent, actions: [{ id, text }], n }
    property var history: []
    // keys of the banners on screen, newest first
    property var banners: []
    property int counter: 0

    // ticks so "2m ago" labels move on
    property var now: new Date()
    Timer { interval: 30000; running: true; repeat: true; onTriggered: root.now = new Date() }

    readonly property bool dnd: Settings.notifDnd
    readonly property int count: history.length

    // the app groups of Notification Center, newest group first: { app, icon, items: [entries] }
    readonly property var groups: {
        const out = [], at = {};
        for (const e of history) {
            const k = e.app || "?";
            if (at[k] === undefined) { at[k] = out.length; out.push({ app: e.app, icon: e.icon, items: [] }); }
            out[at[k]].items.push(e);
        }
        return out;
    }

    // the lock screen (its own process) draws the latest notifications from this file in the run dir
    FileView { id: feedFile; path: Quickshell.env("XDG_RUNTIME_DIR") + "/ishell-notifs.json" }
    function writeFeed() {
        if (!feedFile.path) return;
        const rows = history.slice(0, 5).map(e => ({
            app: e.app, icon: e.icon,
            summary: Settings.notifPreviews ? e.summary : e.app,
            body: Settings.notifPreviews ? e.body : "",
            time: e.time.getTime()
        }));
        feedFile.setText(JSON.stringify(rows));
    }
    onHistoryChanged: writeFeed()
    Component.onCompleted: writeFeed()

    function entry(key) {
        for (const e of history) if (e.key === key) return e;
        return null;
    }

    // ------------------------------------------------------------- server
    NotificationServer {
        id: server
        keepOnReload: true
        bodySupported: true
        bodyMarkupSupported: true
        bodyHyperlinksSupported: false
        actionsSupported: true
        imageSupported: true
        persistenceSupported: true

        onNotification: n => {
            n.tracked = true;
            root.add(n);
        }
    }

    function iconFor(n) {
        // app icon: the hint, else the desktop entry's icon; a path or file:// works as is
        let name = n.appIcon || "";
        if (!name && n.desktopEntry) {
            const de = DesktopEntries.byId(n.desktopEntry) || DesktopEntries.heuristicLookup(n.desktopEntry);
            if (de) name = de.icon || "";
        }
        if (!name && n.appName) {
            const de = DesktopEntries.heuristicLookup(n.appName);
            if (de) name = de.icon || "";
        }
        if (!name) return "";
        if (name.startsWith("/")) return "file://" + name;
        if (name.indexOf("://") >= 0) return name;
        return Quickshell.iconPath(name, true);
    }

    function add(n) {
        const key = ++root.counter;
        const e = {
            key: key,
            app: n.appName || I18n.tr("Notification"),
            icon: iconFor(n),
            image: n.image || "",
            summary: n.summary || "",
            body: n.body || "",
            time: new Date(),
            desktop: n.desktopEntry || "",
            urgent: n.urgency === NotificationUrgency.Critical,
            actions: n.actions.map(a => ({ id: a.identifier, text: a.text })),
            n: n
        };
        // an app replacing its own notification (same id) updates it in place
        const rest = history.filter(x => !(x.n && x.n === n));
        root.history = [e].concat(rest).slice(0, 200);
        n.closed.connect(reason => root.closedByApp(key, reason));

        if (root.dnd && !e.urgent) return;
        if (Settings.notifSound) sound.running = true;
        if (Settings.notifStyle === "island") { root.toIsland(e); return; }
        root.banners = [key].concat(root.banners.filter(k => root.entry(k) && k !== key)).slice(0, 4);
    }

    // Changing the destination must also hide corner banners already on screen.
    Connections {
        target: Settings
        function onNotifStyleChanged() { if (Settings.notifStyle === "island") root.banners = []; }
    }

    // the app (or a timeout it asked for) closed it: drop the banner, and the entry too when
    // the app withdrew it (a chat that was read elsewhere, a finished download that was opened)
    function closedByApp(key, reason) {
        const e = entry(key);
        if (!e) return;
        e.n = null;
        root.banners = banners.filter(k => k !== key);
        if (reason === NotificationCloseReason.CloseRequested) root.history = history.filter(x => x.key !== key);
    }

    // ------------------------------------------------------------- actions
    function hideBanner(key) { root.banners = banners.filter(k => k !== key); }

    // remove from everywhere and tell the app
    function dismiss(key) {
        const e = entry(key);
        root.banners = banners.filter(k => k !== key);
        root.history = history.filter(x => x.key !== key);
        if (e && e.n) { const n = e.n; e.n = null; n.dismiss(); }
    }
    function clearApp(app) {
        for (const e of history.filter(x => x.app === app)) dismiss(e.key);
    }
    function clearAll() {
        for (const e of history.slice()) dismiss(e.key);
    }

    // a click on the notification: its "default" action, else the first one, else focus the app
    function activate(key) {
        const e = entry(key);
        if (!e) return;
        if (e.n) {
            const acts = e.n.actions;
            const def = acts.find(a => a.identifier === "default") || null;
            if (def) def.invoke();
            else focusApp(e);
        } else focusApp(e);
        dismiss(key);
    }
    function invoke(key, id) {
        const e = entry(key);
        if (e && e.n) {
            const a = e.n.actions.find(x => x.identifier === id);
            if (a) a.invoke();
        }
        dismiss(key);
    }
    // bring up the app's window, matched by desktop entry or app name against the window classes
    function focusApp(e) {
        const want = [e.desktop, e.app].filter(x => x).map(x => x.toLowerCase());
        for (const t of Hyprland.toplevels.values) {
            const id = t.wayland ? (t.wayland.appId || "").toLowerCase() : "";
            if (!id || !want.some(w => id === w || id.endsWith("." + w) || id.indexOf(w.replace(/ /g, "")) >= 0)) continue;
            const a = String(t.address);
            Hyprland.dispatch('hl.dsp.focus({ window = "address:' + (a.startsWith("0x") ? a : "0x" + a) + '" })');
            return;
        }
    }

    function ago(t) {
        const s = Math.max(0, (root.now - t) / 1000);
        if (s < 60) return I18n.tr("now");
        const m = Math.floor(s / 60);
        if (m < 60) return I18n.es ? "hace " + m + " min" : m + "m ago";
        const h = Math.floor(m / 60);
        if (h < 24) return I18n.es ? "hace " + h + " h" : h + "h ago";
        return Qt.formatDate(t, I18n.es ? "d/M" : "M/d");
    }

    // strip markup for the island and for one-line previews
    function plain(s) { return s.replace(/<[^>]*>/g, "").replace(/&amp;/g, "&").replace(/&lt;/g, "<").replace(/&gt;/g, ">").replace(/&quot;/g, "\"").replace(/&#39;/g, "'"); }

    // ------------------------------------------------------------- helpers
    Process {
        id: sound
        command: ["pw-play", "--volume", "0.6", "/usr/share/sounds/freedesktop/stereo/message.oga"]
    }

    // ishell-island reads one JSON object per line from this file (its Sources.qml)
    readonly property string islandFile: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/ishell-island.events"
    function toIsland(e) {
        const line = JSON.stringify({ owner: "ishell", actions: e.actions, app: e.app, summary: plain(e.summary), body: plain(e.body), icon: e.icon.replace(/^file:\/\//, ""),
                                      image: e.image, uid: e.key, urgency: e.urgent ? 2 : 1 });
        Quickshell.execDetached(["sh", "-c", "printf '%s\\n' \"$1\" >> \"$2\"", "sh", line, root.islandFile]);
    }

    // `qs -p ~/Claude/iShell ipc call notifications dnd` toggles Do Not Disturb, `clear` empties the list
    IpcHandler {
        target: "notifications"
        function dnd(): void { Settings.set("notifications.dnd", !Settings.notifDnd); }
        function clear(): void { root.clearAll(); }
        function dismiss(key: int): void { root.dismiss(key); }
        function activate(key: int): void { root.activate(key); }
        function action(key: int, id: string): void { root.invoke(key, id); }
    }
}
