import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import "../"
import "../widgets"

// Desktop widgets: the cards of whoissaaif/desk-widgets (MIT), rebuilt in QML. Each widget is its own small layer-shell
// window on the Bottom layer (above the wallpaper, below every app), so nothing covers the desktop and clicks elsewhere pass through.
// Drag a widget to move it. Desktop menu > Edit Widgets… shows the gallery, a remove (−) badge and an appearance (◐) button.
// Layout is kept in settings.json: deskWidgets [{ id, type, x, y, look, cfg }].
Scope {
    id: root
    readonly property var catalog: [
        { type: "calendar",   title: "Calendar",     file: "DWCalendar",   w: 364, h: 170 },
        { type: "weather",    title: "Weather",      file: "DWWeather",    w: 364, h: 170 },
        { type: "focus",      title: "Focus Timer",  file: "DWFocus",      w: 170, h: 170 },
        { type: "reminders",  title: "Reminders",    file: "DWReminders",  w: 364, h: 170 },
        { type: "notes",      title: "Notes",        file: "DWNotes",      w: 170, h: 170 },
        { type: "system",     title: "System",       file: "DWSystem",     w: 170, h: 170 },
        { type: "photos",     title: "Photo Frame",  file: "DWPhoto",      w: 364, h: 170 },
        { type: "nowplaying", title: "Now Playing",  file: "DWNowPlaying", w: 364, h: 170 },
        { type: "github",     title: "GitHub",       file: "DWGithub",     w: 364, h: 170 }

    ]
    function spec(type) { for (const c of catalog) if (c.type === type) return c; return null; }
    function entryOf(id) { for (const e of Settings.deskWidgets) if (e.id === id) return e; return null; }
    function commit(list) { Settings.set("deskWidgets", list); }
    function patch(id, fn) { commit(Settings.deskWidgets.map(e => e.id === id ? fn(Object.assign({}, e)) : e)); }
    function add(type) {
        const list = Settings.deskWidgets.slice(), sp = spec(type);
        if (!sp) return;
        const gap = 14;
        const busy = (x, y) => list.some(e => { const o = spec(e.type); return o && x < e.x + o.w + gap && e.x < x + sp.w + gap && y < e.y + o.h + gap && e.y < y + sp.h + gap; });
        let px = 40, py = 60;
        search: for (let y = 60; y < 1000; y += 20) for (let x = 40; x < 1500; x += 20) if (!busy(x, y)) { px = x; py = y; break search; }
        list.push({ id: type + "-" + Date.now().toString(36), type: type, x: px, y: py, look: "dark", cfg: ({}) });
        commit(list);
    }
    function remove(id) { commit(Settings.deskWidgets.filter(e => e.id !== id)); }
    function cycleLook(id) { patch(id, e => { e.look = e.look === "dark" ? "light" : e.look === "light" ? "vibrant" : "dark"; return e; }); }

    // the windows are keyed by id, so they are not rebuilt when only a position / setting changes
    property var ids: []
    function syncIds() {
        const n = Settings.deskWidgets.filter(e => spec(e.type) !== null).map(e => e.id);
        if (n.join("|") !== ids.join("|")) ids = n;
    }
    Connections { target: Settings; function onDataChanged() { root.syncIds(); } }
    Component.onCompleted: syncIds()

    Variants {
        model: root.ids
        PanelWindow {
            id: win
            required property string modelData
            readonly property var entry: root.entryOf(modelData)
            readonly property var sp: entry ? root.spec(entry.type) : null
            screen: Quickshell.screens.length ? Quickshell.screens[0] : null
            visible: entry !== null && sp !== null
            anchors { top: true; left: true }
            margins { left: dragging ? dx : (entry ? entry.x : 0); top: dragging ? dy : (entry ? entry.y : 0) }
            implicitWidth: sp ? sp.w : 170
            implicitHeight: sp ? sp.h : 170
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "ishell-deskwidget"
            WlrLayershell.layer: WlrLayer.Bottom
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            property bool dragging: false
            property real dx: 0
            property real dy: 0
            property real px: 0
            property real py: 0
            function beginDrag(m) { px = m.x; py = m.y; dx = entry.x; dy = entry.y; dragging = true; }
            function moveDrag(m) { if (dragging) { dx = Math.max(0, dx + m.x - px); dy = Math.max(0, dy + m.y - py); } }
            function endDrag() { if (!dragging) return; dragging = false; const x = Math.round(dx), y = Math.round(dy); root.patch(modelData, e => { e.x = x; e.y = y; return e; }); }

            Item {
                anchors.fill: parent
                MouseArea {   // blank parts of a widget drag it
                    anchors.fill: parent
                    onPressed: m => win.beginDrag(m)
                    onPositionChanged: m => win.moveDrag(m)
                    onReleased: win.endDrag()
                }
                Loader {
                    id: ld
                    anchors.fill: parent
                    source: win.sp ? (win.sp.face ? Qt.resolvedUrl("../srp-shot/srp/widgets/faces/" + win.sp.face) : Qt.resolvedUrl("../widgets/" + win.sp.file + ".qml")) : ""
                    onLoaded: {
                        if (win.sp.face) return;   // Astrax faces paint their own Apple card and need no wiring
                        item.look = Qt.binding(() => win.entry ? win.entry.look : "dark");
                        item.cfg = Qt.binding(() => win.entry && win.entry.cfg ? win.entry.cfg : ({}));
                        item.editing = Qt.binding(() => Sys.widgetsEditing);
                        item.wid = win.modelData;
                        item.saveCfg.connect((k, v) => root.patch(win.modelData, e => { e.cfg = Object.assign({}, e.cfg || {}); e.cfg[k] = v; return e; }));
                    }
                }
                // Edit Widgets: outline, drag from anywhere, remove and appearance buttons
                Rectangle {
                    anchors.fill: parent; visible: Sys.widgetsEditing
                    radius: 22; color: Qt.rgba(0, 0, 0, 0.12); border.width: 1.5; border.color: Qt.rgba(1, 1, 1, 0.55)
                    MouseArea {
                        anchors.fill: parent; cursorShape: Qt.SizeAllCursor
                        onPressed: m => win.beginDrag(m)
                        onPositionChanged: m => win.moveDrag(m)
                        onReleased: win.endDrag()
                    }
                    Rectangle {
                        x: 8; y: 8; width: 24; height: 24; radius: 12; color: "#ff453a"
                        Rectangle { anchors.centerIn: parent; width: 10; height: 2; radius: 1; color: "white" }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.remove(win.modelData) }
                    }
                    Rectangle {
                        visible: !win.sp || !win.sp.face
                        x: parent.width - 8 - 74; y: 8; width: 74; height: 24; radius: 12; color: Qt.rgba(0, 0, 0, 0.55)
                        Text { anchors.centerIn: parent; text: win.entry ? win.entry.look.charAt(0).toUpperCase() + win.entry.look.slice(1) : ""; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 11; font.weight: Font.DemiBold }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.cycleLook(win.modelData) }
                    }
                }
            }
        }
    }

    // the gallery, shown while editing
    PanelWindow {
        id: gallery
        screen: Quickshell.screens.length ? Quickshell.screens[0] : null
        visible: Sys.widgetsEditing
        anchors { top: true }
        margins.top: 40
        implicitWidth: 540
        implicitHeight: 72 + Math.ceil(root.catalog.length / 3) * 38
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "ishell-deskwidget-gallery"
        WlrLayershell.layer: WlrLayer.Overlay
        Rectangle {
            anchors.fill: parent; radius: 18; color: Qt.rgba(0.1, 0.1, 0.11, 0.9); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
            Text { x: 20; y: 16; text: "Widgets"; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold }
            Rectangle {
                x: parent.width - 20 - 64; y: 14; width: 64; height: 26; radius: 13; color: Theme.blue
                Text { anchors.centerIn: parent; text: "Done"; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Sys.widgetsEditing = false }
            }
            Grid {
                x: 20; y: 56; columns: 3; spacing: 8
                Repeater {
                    model: root.catalog
                    delegate: Rectangle {
                        required property var modelData
                        width: 162; height: 30; radius: 9; color: Qt.rgba(1, 1, 1, 0.1)
                        Text { anchors.verticalCenter: parent.verticalCenter; x: 12; text: "+  " + modelData.title; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.add(modelData.type) }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "widgets"
        function edit(): void { Sys.widgetsEditing = !Sys.widgetsEditing; }
        function add(type: string): void { root.add(type); }
    }
}
