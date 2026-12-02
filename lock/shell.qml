import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Services.Pam
import Quickshell.Io

// IShell lock: session lock with the iPhone's lock screen.
//   ishell-lock          real lock (ext-session-lock)
//   ishell-lock --test   ordinary full-screen windows instead of a session lock; Esc quits, 60 s safety timeout
// Unlock: Face ID first (Howdy through the root-side astrax-faceid socket), PAM password as the fallback.
ShellRoot {
    id: root

    readonly property bool testMode: Quickshell.env("ISHELL_LOCK_TEST") === "1"
    readonly property string user: Quickshell.env("USER")
    readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/ishell-lock"

    property string password: ""
    property string state: "idle"        // idle | auth | fail | ok
    property int failCount: 0
    property int unlockDelay: 520        // ms between the unlock and quitting; a lock style may raise it (CanopyLock plays a black screen)
    property bool unlocking: false
    property string face: "off"          // off | scan | ok | fail
    readonly property bool faceEnabled: !testMode || Quickshell.env("ISHELL_LOCK_FACE") === "1"

    // latest notifications, written by the shell (Notifs.qml)
    property var notifs: []
    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/ishell-notifs.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.notifs = JSON.parse(text()); } catch (e) { root.notifs = []; } }
    }

    // the wallpaper IShell uses (settings.json), read once
    property string wallpaper: ""
    property bool dnd: false
    // lock style: "ios" (the iPhone's lock) or "canopy" (plugin Canopy, lock/CanopyLock.qml, used only if that file exists)
    property string lockStyle: "ios"
    property string canopyCardGlass: "frost"   // plugin option "cardGlass": frost (the menus / Dock glass) | lens (Astrax Liquid Glass v5)
    property bool canopyBigArt: false      // plugin option "bigArt": the music card as Canopy's "art expand" look
    property bool settingsRead: false
    FileView {
        path: Quickshell.env("HOME") + "/.config/ishell/settings.json"
        onLoaded: {
            try {
                const j = JSON.parse(text());
                root.wallpaper = j.wallpaper.source || "";
                root.dnd = !!(j.notifications && j.notifications.dnd);
                const c = j.plugins && j.plugins.canopy;
                if (c && c.enabled === true && c.lock === true) root.lockStyle = "canopy";
                if (c && c.bigArt === true) root.canopyBigArt = true;
                if (c && c.cardGlass === "lens") root.canopyCardGlass = "lens";
            } catch (e) {}
            root.settingsRead = true;
        }
        onLoadFailed: root.settingsRead = true
    }

    // one screen of the lock in the chosen style; if the Canopy file is missing or broken it falls back to the iPhone style
    component LockUi: Item {
        id: lu
        property string screenName: ""
        Loader {
            id: ld
            anchors.fill: parent
            active: root.settingsRead
            property bool fellBack: false
            Component.onCompleted: load()
            onActiveChanged: if (active) load()
            function load() {
                if (!active) return;
                const file = root.lockStyle === "canopy" && !fellBack ? "CanopyLock.qml" : "LockScreen.qml";
                setSource(file, { app: root, screenName: lu.screenName });
            }
            onStatusChanged: if (status === Loader.Error && !fellBack) { fellBack = true; load(); }
        }
    }

    function startFace() {
        if (!faceEnabled || face === "scan") return;
        face = "scan";
        faceSock.connected = true;
    }
    function submit() {
        if (state === "auth" || state === "ok" || password.length === 0) return;
        state = "auth";
        pam.start();
    }
    function quit() {
        // the screen snapshots hold what was on screen; they are deleted a moment after the windows are gone (deleting them while the lock still shows them blanks it)
        Quickshell.execDetached(["sh", "-c", "sleep 2; rm -rf \"$1\"", "sh", runDir]);
        Qt.quit();
    }
    function finishUnlock() { unlocking = true; unlockTimer.start(); }

    Socket {
        id: faceSock
        path: "/run/ishell-faceid-not-installed.sock"
        onConnectedChanged: if (connected) { write("verify\n"); flush(); }
        parser: SplitParser {
            onRead: line => {
                if (root.face !== "scan") return;
                if (line.trim() === "ok") { root.face = "ok"; root.state = "ok"; faceHold.start(); }
                else root.face = "fail";
                faceSock.connected = false;
            }
        }
        onError: if (root.face === "scan") root.face = "fail"
    }
    Timer { running: root.face === "scan"; interval: 14000; onTriggered: if (root.face === "scan") { root.face = "fail"; faceSock.connected = false; } }
    Component.onCompleted: startFace()

    PamContext {
        id: pam
        config: Quickshell.env("ISHELL_LOCK_PAM") || "login"
        user: root.user
        onPamMessage: { if (responseRequired) respond(root.password); }
        onCompleted: result => {
            root.password = "";
            if (result === PamResult.Success) { root.state = "ok"; root.finishUnlock(); }
            else { root.failCount++; root.state = "fail"; failTimer.restart(); }
        }
        onError: { root.password = ""; root.state = "fail"; failTimer.restart(); }
    }
    // Face ID matched: let the success animation play in the island card (about 0.9 s) before the screen slides up
    Timer { id: faceHold; interval: 1150; onTriggered: root.finishUnlock() }
    Timer { id: failTimer; interval: 1900; onTriggered: if (root.state === "fail") root.state = "idle" }
    Timer {
        id: unlockTimer
        interval: root.unlockDelay       // the lock slides up before the screens come back
        onTriggered: { if (!root.testMode) lock.locked = false; root.quit(); }
    }
    Timer { running: root.testMode; interval: 60000; onTriggered: root.quit() }

    // ---- real lock
    WlSessionLock {
        id: lock
        locked: !root.testMode
        WlSessionLockSurface {
            id: surf
            color: "black"
            LockUi { anchors.fill: parent; screenName: surf.screen ? surf.screen.name : "" }
        }
    }

    // ---- test mode: normal windows
    // test mode only: ISHELL_LOCK_ONLY=<output> opens the test windows on that output alone (e.g. a headless virtual screen)
    readonly property var testScreens: {
        const only = Quickshell.env("ISHELL_LOCK_ONLY");
        const r = [];
        for (const sc of Quickshell.screens) if (!only || sc.name === only) r.push(sc);
        return r;
    }
    Variants {
        model: root.testMode ? root.testScreens : []
        PanelWindow {
            id: win
            required property var modelData
            screen: modelData
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "ishell-lock-test"
            WlrLayershell.keyboardFocus: Quickshell.env("ISHELL_LOCK_NOINPUT") === "1" ? WlrKeyboardFocus.None : WlrKeyboardFocus.Exclusive
            color: "black"
            LockUi { anchors.fill: parent; screenName: win.screen ? win.screen.name : "" }
        }
    }
}
