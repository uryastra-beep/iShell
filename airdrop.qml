//@ pragma UseQApplication
//@ pragma AppId com.ishell.airdrop
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "apps/mac"
import "apps/airdrop"
import "apps/airdrop/Fmt.js" as Fmt

// iShell Airdrop: send files to LocalSend devices (iPhone, Android, other PCs) and manage what you received.
// The look is the dark macOS Finder > AirDrop window (measured from the real window), native QML: no compile step. The window title bar and its traffic lights come from iShell (hyprbars), so none here.
// Talks to the daemon localsend-airdrop over its Unix socket ($XDG_RUNTIME_DIR/airdrop.sock, override with AIRDROP_SOCK).
//   ishell airdrop        (or: qs -p <iShell folder>/airdrop.qml --no-duplicate)
ShellRoot {
    id: app

    // ---- state
    property var st: null                    // /api/state
    property var files: []                   // /api/files
    property bool loadedFiles: false
    property bool offline: false
    property var picked: []                  // files chosen to send: [{path, name}]
    property var pendingDevice: null         // a device was clicked with no files yet: send as soon as one is chosen
    property bool adding: false
    property bool scanning: false
    property bool addBusy: false
    property string view: "send"
    property var hist: ["send"]
    property int pos: 0
    property string lastDone: ""
    property var told: ({})
    property bool stateBusy: false
    property int toastSeq: 0
    signal flyRequested(string fp)
    readonly property var me: app

    readonly property string sock: Quickshell.env("AIRDROP_SOCK") || ((Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/airdrop.sock")
    readonly property var nearby: st ? st.devices.filter(d => d.online && !d.blocked) : []
    readonly property var activeStates: ["queued", "pending", "waiting", "receiving", "sending"]
    readonly property var live: st ? st.transfers.filter(t => activeStates.indexOf(t.state) >= 0) : []
    readonly property var pending: live.filter(t => t.state === "pending")
    readonly property var lead: live.find(t => t.state !== "pending")
    readonly property var titles: ({ send: "AirDrop", inbox: "Recibidos", devices: "Dispositivos", settings: "Ajustes" })
    readonly property string status: {
        if (view === "send") return picked.length ? Fmt.plural(picked.length, "archivo listo", "archivos listos") + " para enviar" : Fmt.plural(nearby.length, "dispositivo cerca", "dispositivos cerca");
        if (view === "inbox") return loadedFiles ? Fmt.plural(files.length, "archivo", "archivos") + " · " + Fmt.size(files.reduce((n, f) => n + f.size, 0)) : "";
        if (view === "devices") return Fmt.plural(st ? st.devices.length : 0, "dispositivo", "dispositivos");
        return "";
    }

    // ---- daemon
    Component { id: reqComp; Req {} }
    function call(method, path, body, ok, fail) {
        const cmd = ["curl", "-s", "--max-time", "10", "--unix-socket", sock, "-X", method, "-H", "content-type: application/json"];
        if (method === "POST") cmd.push("-d", JSON.stringify(body || {}));
        cmd.push("http://localhost" + path);
        reqComp.createObject(app, { command: cmd, cb: ok, fail: fail, running: true });
    }
    function refreshState() {
        if (stateBusy) return;
        stateBusy = true;
        call("GET", "/api/state", null, o => {
            stateBusy = false; st = o; offline = false;
            const done = o.transfers.filter(t => t.state === "done").map(t => t.id).join();
            if (done !== lastDone) { lastDone = done; refreshFiles(); }
            for (const t of o.transfers) {   // one notice when an outgoing transfer ends
                if (t.dir !== "out" || t.end === 0 || told[t.id]) continue;
                told[t.id] = true;
                const n = t.files.length;
                if (t.state === "done") toast("Enviado", (n === 1 ? t.files[0].name : n + " archivos") + " → " + t.alias, "ok");
                else if (t.state === "declined") toast("Rechazado", t.alias + " no aceptó los archivos", "bad");
                else if (t.state === "error") toast("No se pudo enviar", t.error || t.alias, "bad");
            }
        }, e => { stateBusy = false; offline = true; });
    }
    function refreshFiles() { call("GET", "/api/files", null, o => { files = o.files; loadedFiles = true; }, e => { loadedFiles = true; }); }

    function latest(fp) {
        if (!st) return undefined;
        return st.transfers.find(t => t.dir === "out" && t.fp === fp && (t.end === 0 || Date.now() / 1000 - t.end < 4));
    }
    function pct(t) { return t.total ? t.done / t.total : 0; }
    function sendLabel(t) {
        if (!t) return "";
        switch (t.state) {
        case "waiting": return "Esperando respuesta…";
        case "sending": return "Enviando " + Math.round(pct(t) * 100) + " %";
        case "done": return "Enviado";
        case "declined": return "Rechazado";
        case "busy": return "Ocupado";
        case "canceled": return "Cancelado";
        case "error": return "No se pudo enviar";
        default: return "";
        }
    }
    function verb(t) { return t.dir === "in" ? (t.state === "queued" ? "En cola" : "Recibiendo") : (t.state === "waiting" ? "Esperando a" : "Enviando a"); }

    function addPicked(paths) {
        const have = {}; for (const f of picked) have[f.path] = true;
        const add = []; for (const p of paths) if (!have[p]) add.push({ path: p, name: p.split("/").pop() || p });
        if (add.length) picked = picked.concat(add);
    }
    function pick() { openPanel.shown = true; }
    function sendTo(d, extra) {
        const t = latest(d.fp);
        if (t && ["waiting", "sending", "queued"].indexOf(t.state) >= 0) { call("POST", "/api/cancel", { id: t.id }, o => refreshState()); return; }
        if (extra) addPicked(extra);
        if (picked.length === 0) { pendingDevice = d; pick(); return; }
        flyRequested(d.fp);
        const paths = picked.map(f => f.path); picked = [];
        call("POST", "/api/send", { fp: d.fp, paths: paths }, o => refreshState(), e => toast("No se pudo enviar", e, "bad"));
    }
    function saveSettings(patch, msg) {
        call("POST", "/api/settings", patch, o => { refreshState(); if (msg) toast(msg, "", "ok"); }, e => toast("No se pudo guardar", e, "bad"));
    }
    function deviceAction(fp, a, msg) {
        call("POST", "/api/device", { fp: fp, action: a }, o => { refreshState(); if (msg) toast(msg[0], msg[1], "ok"); }, e => toast("No se pudo completar", e, "bad"));
    }
    function fileAction(action, paths, dest, cb) {
        call("POST", "/api/files/action", { action: action, paths: paths, dest: dest }, o => { if (cb) cb(); }, e => toast("No se pudo completar", e, "bad"));
    }
    function moveTo(paths, cb) { mover.cb = cb; mover.running = true; }
    function rescan() {
        scanning = true;
        call("POST", "/api/scan", {}, o => {}, e => {});
        scanTimer.restart();
    }
    function addIp(ip) {
        addBusy = true;
        call("POST", "/api/device/add", { ip: ip }, o => { addBusy = false; refreshState(); toast("Dispositivo añadido", ip, "ok"); adding = false; },
            e => { addBusy = false; toast("No se encontró el dispositivo", e, "bad"); });
    }
    function answer(id, ok) { call("POST", "/api/decision", { id: id, accept: ok }, o => refreshState()); }

    // ---- navigation (a Finder-like history)
    function go(v) { if (v === view) return; hist = hist.slice(0, pos + 1).concat([v]); pos = hist.length - 1; view = v; }
    function back() { if (pos > 0) { pos--; view = hist[pos]; } }
    function fwd() { if (pos < hist.length - 1) { pos++; view = hist[pos]; } }

    // ---- notices
    ListModel { id: toasts }
    function toast(title, text, tone) { toasts.append({ tid: ++toastSeq, title: title, text: text || "", tone: tone || "ok", until: Date.now() + 3600 }); }
    Timer { interval: 300; repeat: true; running: toasts.count > 0; onTriggered: { for (let i = toasts.count - 1; i >= 0; i--) if (toasts.get(i).until < Date.now()) toasts.remove(i); } }

    Timer { interval: app.live.length ? 400 : 1200; repeat: true; running: true; triggeredOnStart: true; onTriggered: app.refreshState() }
    Timer { interval: 6000; repeat: true; running: true; triggeredOnStart: true; onTriggered: app.refreshFiles() }
    Timer { id: scanTimer; interval: 2200; onTriggered: { app.refreshState(); app.scanning = false; } }
    Process {
        id: mover
        property var cb: null
        command: ["zenity", "--file-selection", "--directory", "--title=Mover a…"]
        stdout: StdioCollector { id: moverOut }
        onExited: code => { const d = moverOut.text.trim(); if (code === 0 && d && cb) cb(d); }
    }
    Process {   // float + center the window like the other iShell apps
        id: rule
        command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.ishell.airdrop)$\" }, float = true, center = true, size = { 960, 640 } })"]
    }
    Component.onCompleted: { const f = Quickshell.env("ISHELL_AIRDROP_FILE"); if (f) addPicked([f]); if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("ISHELL_HARNESS")) rule.running = true }
    IpcHandler { target: "airdrop"; function show(): void { window.visible = true; } function goto(v: string): void { app.go(v); window.visible = true; } function send(path: string): void { app.addPicked([path]); app.go("send"); window.visible = true; } }

    FloatingWindow {
        id: window
        title: "AirDrop"
        implicitWidth: 960; implicitHeight: 640
        minimumSize: Qt.size(760, 520)
        color: AirStyle.bg
        visible: true
        onClosed: Qt.quit()

        Item {
            id: root
            anchors.fill: parent
            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onPressed: e => {
                const ctrl = (e.modifiers & Qt.ControlModifier) !== 0, alt = (e.modifiers & Qt.AltModifier) !== 0;
                if (ctrl && e.key === Qt.Key_1) { app.go("send"); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_2) { app.go("inbox"); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_3) { app.go("devices"); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_Comma) { app.go("settings"); e.accepted = true; }
                else if (alt && e.key === Qt.Key_Left) { app.back(); e.accepted = true; }
                else if (alt && e.key === Qt.Key_Right) { app.fwd(); e.accepted = true; }
            }
            Timer {   // harness: ISHELL_SHOT=<png> saves the window after a delay and quits (ISHELL_AIRDROP_VIEW picks the view)
                interval: parseInt(Quickshell.env("ISHELL_SHOT_DELAY") || "2500"); running: !!Quickshell.env("ISHELL_SHOT")
                onTriggered: {
                    const v = Quickshell.env("ISHELL_AIRDROP_VIEW"); if (v) app.go(v);
                    const d = Quickshell.env("ISHELL_AIRDROP_DEMO");   // adding | toast | picked | panel
                    if (d === "adding") app.adding = true;
                    else if (d === "toast") { app.toast("Enviado", "informe.pdf → iPhone de Santi", "ok"); app.toast("Rechazado", "Nice Lemon no aceptó los archivos", "bad"); }
                    else if (d === "picked") app.addPicked(["/home/x/informe.pdf", "/home/x/foto.png"]);
                    else if (d === "panel") app.pick();
                    grabDelay.start();
                }
            }
            Timer { id: grabDelay; interval: 900; onTriggered: root.grabToImage(r => { r.saveToFile(Quickshell.env("ISHELL_SHOT")); Qt.quit(); }) }

            // ================================================ sidebar
            Rectangle {
                id: side
                x: 0; y: 0; width: 160; height: parent.height; color: AirStyle.side
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: AirStyle.sep }
                Column {
                    x: 10; y: 12; width: parent.width - 20; spacing: 1
                    component Sec: Text { topPadding: 14; bottomPadding: 4; leftPadding: 10; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tXs; font.weight: Font.DemiBold }
                    component Item2: Rectangle {
                        id: it
                        property string vid: ""
                        property string label: ""
                        property string symbol: ""
                        property bool mark: false
                        width: parent.width; height: 27; radius: 6
                        color: app.view === vid ? AirStyle.sel : (ima.pressed ? AirStyle.press : (ima.containsMouse ? AirStyle.hover : "transparent"))
                        Accessible.name: label; Accessible.role: Accessible.Button
                        AirMark { visible: it.mark; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 17; color: AirStyle.sys }
                        MacIcon { visible: !it.mark; x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: it.symbol; size: 17; color: AirStyle.sys }
                        Text { x: 35; width: parent.width - 40; anchors.verticalCenter: parent.verticalCenter; text: it.label; elide: Text.ElideRight; color: "#ededed"; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd }
                        MouseArea { id: ima; anchors.fill: parent; hoverEnabled: true; onClicked: app.go(it.vid) }
                    }
                    Sec { text: "Favoritos"; topPadding: 4 }
                    Item2 { vid: "send"; label: "AirDrop"; mark: true }
                    Item2 { vid: "inbox"; label: "Recibidos"; symbol: "arrow.down.circle" }
                    Item2 { vid: "devices"; label: "Dispositivos"; symbol: "iphone" }
                    Sec { text: "General" }
                    Item2 { vid: "settings"; label: "Ajustes"; symbol: "gearshape.fill" }
                }
                Column {   // request + live transfer cards, bottom of the sidebar
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 10; rightMargin: 10; bottomMargin: 12 }
                    spacing: 8
                    Rectangle {
                        visible: app.pending.length > 0
                        width: parent.width; height: ask.height + 24; radius: 8; color: AirStyle.sel
                        Column {
                            id: ask; x: 12; y: 12; width: parent.width - 24; spacing: 8
                            Text { width: parent.width; wrapMode: Text.Wrap; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm; textFormat: Text.StyledText
                                text: app.pending.length ? "<b><font color=\"#ececec\">" + app.pending[0].alias + "</font></b> quiere enviarte " + (app.pending[0].files.length === 1 ? app.pending[0].files[0].name : app.pending[0].files.length + " archivos") : "" }
                            Row { spacing: 8; width: parent.width
                                Rectangle { width: (parent.width - 8) / 2; height: 24; radius: 6; color: AirStyle.accent
                                    Text { anchors.centerIn: parent; text: "Aceptar"; color: "#ffffff"; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm; font.weight: Font.Medium }
                                    MouseArea { anchors.fill: parent; onClicked: app.answer(app.pending[0].id, true) } }
                                Rectangle { width: (parent.width - 8) / 2; height: 24; radius: 6; color: AirStyle.press
                                    Text { anchors.centerIn: parent; text: "Rechazar"; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm; font.weight: Font.Medium }
                                    MouseArea { anchors.fill: parent; onClicked: app.answer(app.pending[0].id, false) } }
                            }
                        }
                    }
                    Rectangle {
                        visible: app.lead !== undefined
                        width: parent.width; height: lv.height + 24; radius: 8; color: AirStyle.sel
                        Column {
                            id: lv; x: 12; y: 12; width: parent.width - 24; spacing: 8
                            Text { width: parent.width; elide: Text.ElideRight; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm; textFormat: Text.StyledText
                                text: app.lead ? "<b><font color=\"#ececec\">" + app.verb(app.lead) + "</font></b> " + app.lead.alias + (app.live.length > 1 ? " y " + (app.live.length - 1) + " más" : "") : "" }
                            Rectangle { width: parent.width; height: 4; radius: 2; color: AirStyle.press; clip: true
                                Rectangle { height: parent.height; radius: 2; color: AirStyle.accent
                                    width: app.lead && (app.lead.state === "receiving" || app.lead.state === "sending") ? Math.max(2, parent.width * app.pct(app.lead)) : parent.width * 0.4
                                    Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                                    NumberAnimation on x { running: app.lead !== undefined && app.lead.state !== "receiving" && app.lead.state !== "sending"; from: -40; to: 160; duration: 1400; loops: Animation.Infinite } }
                            }
                        }
                    }
                }
            }

            // ================================================ main
            Item {
                x: 160; y: 0; width: parent.width - 160; height: parent.height
                Rectangle {   // toolbar
                    id: bar
                    width: parent.width; height: 52; color: AirStyle.bar
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: AirStyle.sep }
                    Row {
                        x: 12; anchors.verticalCenter: parent.verticalCenter; spacing: 2
                        AirTool { symbol: "chevron.left"; iconSize: 19; tip: "Atrás"; enabled2: app.pos > 0; tint: app.pos > 0 ? "#b6b6b6" : "#5f5f5f"; onClicked: app.back() }
                        AirTool { symbol: "chevron.right"; iconSize: 19; tip: "Adelante"; enabled2: app.pos < app.hist.length - 1; tint: app.pos < app.hist.length - 1 ? "#b6b6b6" : "#5f5f5f"; onClicked: app.fwd() }
                    }
                    Text { x: 12 + 66 + 10; anchors.verticalCenter: parent.verticalCenter; text: app.titles[app.view]; color: "#eaeaea"; font.family: AirStyle.font; font.pixelSize: AirStyle.tLg; font.weight: Font.DemiBold }
                    Row {
                        visible: app.view === "send" || app.view === "devices"
                        anchors { right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        spacing: 2
                        AirTool { symbol: "arrow.counterclockwise"; flip: true; spin: app.scanning; iconSize: 19; tip: "Buscar de nuevo"; onClicked: app.rescan() }
                        AirTool { symbol: "plus"; iconSize: 20; tip: "Añadir por IP"; onClicked: app.adding = true }
                    }
                }

                Item {
                    id: content
                    y: bar.height; width: parent.width; height: parent.height - bar.height - 28; clip: true
                    Loader {
                        id: page
                        anchors.fill: parent
                        active: !app.offline
                        sourceComponent: app.view === "send" ? radarC : app.view === "inbox" ? inboxC : app.view === "devices" ? devicesC : settingsC
                        onSourceComponentChanged: fade.restart()
                        NumberAnimation { id: fade; target: page; property: "opacity"; from: 0; to: 1; duration: 180; easing.type: Easing.OutCubic }
                    }
                    Component { id: radarC; RadarView { app: me } }
                    Component { id: inboxC; ReceivedView { app: me } }
                    Component { id: devicesC; DevicesView { app: me } }
                    Component { id: settingsC; SettingsView { app: me } }
                    Rectangle { visible: app.offline; anchors.fill: parent; color: AirStyle.bg
                        AirEmpty { title: "El servicio de Airdrop no está activo"; text: "Instálalo con: ishell airdrop-service install (o: systemctl --user start localsend-airdrop)"
                            MacIcon { anchors.horizontalCenter: parent.horizontalCenter; symbol: "network"; size: 40; color: AirStyle.faint }
                            action: AirBtn { x: (parent.width - width) / 2; kind: "primary"; text: "Reintentar"; onClicked: app.refreshState() } } }
                }

                Rectangle {   // status bar
                    y: parent.height - 28; width: parent.width; height: 28; color: AirStyle.bar
                    Rectangle { width: parent.width; height: 1; color: AirStyle.sep }
                    AirTool { visible: app.view === "send" && app.picked.length > 0; x: 8; anchors.verticalCenter: parent.verticalCenter; implicitWidth: 26; implicitHeight: 22; symbol: "xmark"; iconSize: 13; tip: "Quitar archivos"; onClicked: app.picked = [] }
                    Text { anchors.centerIn: parent; text: app.status; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd }
                }
            }

            // ================================================ overlays
            Column {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 24 }
                spacing: 8; z: 200
                Repeater {
                    model: toasts
                    delegate: Rectangle {
                        id: tt
                        required property int tid
                        required property string title
                        required property string text
                        required property string tone
                        readonly property color c: tone === "ok" ? AirStyle.ok : AirStyle.bad
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Math.min(420, Math.max(260, tc.implicitWidth + 28 + 12 + 24 + 36)); height: 52; radius: 7
                        color: "#3a3a3c"; border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
                        NumberAnimation on opacity { from: 0; to: 1; duration: 260; easing.type: Easing.OutCubic }
                        Rectangle { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 28; height: 28; radius: 14; color: Qt.rgba(tt.c.r, tt.c.g, tt.c.b, 0.18)
                            MacIcon { anchors.centerIn: parent; symbol: tt.tone === "ok" ? "checkmark" : "xmark"; size: 14; color: tt.c } }
                        Column { id: tc; x: 52; anchors.verticalCenter: parent.verticalCenter; width: parent.width - 52 - 40
                            Text { width: parent.width; elide: Text.ElideRight; text: tt.title; color: AirStyle.text; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd; font.weight: Font.DemiBold }
                            Text { visible: tt.text !== ""; width: parent.width; elide: Text.ElideRight; text: tt.text; color: AirStyle.dim; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm } }
                    }
                }
            }
            AirDialog {
                open: app.adding; input: true; busy: app.addBusy
                title: "Añadir por dirección IP"; text: "Úsalo si tu dispositivo no aparece solo. Ábrelo con LocalSend en la misma red."
                placeholder: "192.168.1.20"; confirmLabel: "Añadir dispositivo"
                onCancelled: app.adding = false
                onConfirmed: v => app.addIp(v)
            }
            MacOpenPanel {
                id: openPanel
                title: "Elegir archivos para enviar"
                onChosen: path => { app.addPicked([path]); if (app.pendingDevice) { const d = app.pendingDevice; app.pendingDevice = null; app.sendTo(d, null); } }
                onShownChanged: if (!shown) Qt.callLater(() => { app.pendingDevice = null; })
            }
        }
    }
}
