import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"

// The Dock, native to iShell (off by default: Settings > Desktop & Dock > "iShell Dock"; the independent Astrax Dock keeps working
// and has its own switch, so turn one of them off). Pinned apps, running apps with an indicator, cosine magnification, Dock on the
// bottom / left / right, a right-click menu (windows, Keep in Dock, Quit) and the Trash. Glass = the compositor's blur plus tint (hypr/ishell.lua).
// Not in this first version: drag to reorder, genie minimize, dropping files on the Trash.
Scope {
    id: dock

    readonly property bool horizontal: Settings.dockPosition === "bottom"
    readonly property real icon: Settings.dockSize
    readonly property real zoom: Settings.dockMagnification ? Settings.dockZoom / 100 : 1

    // ---- the tiles: pinned apps, then running ones that are not pinned, a separator, the Trash
    readonly property var tiles: {
        const ready = DesktopEntries.applications.values.length;   // re-evaluate once the .desktop files are in
        const groups = {};
        for (const tl of Hyprland.toplevels.values) {
            const cls = tl.wayland ? tl.wayland.appId || "" : "";
            if (!cls || /^(widget-|widget4-|widget5-|ishell)/.test(cls)) continue;
            const entry = DesktopEntries.heuristicLookup(cls);
            const key = entry ? entry.id : cls;
            if (!groups[key]) groups[key] = { id: key, name: entry ? entry.name : cls, icon: entry ? entry.icon : cls, entry: entry, windows: [], pinned: false };
            groups[key].windows.push(tl);
        }
        const out = [], used = {};
        for (const id of Settings.dockApps) {
            const entry = DesktopEntries.byId(id);
            if (!entry || used[entry.id]) continue;
            const g = groups[entry.id] || { id: entry.id, name: entry.name, icon: entry.icon, entry: entry, windows: [] };
            g.pinned = true; out.push(g); used[entry.id] = true;
        }
        const running = Object.keys(groups).filter(k => !used[k]).map(k => groups[k]);
        if (out.length && running.length) out.push({ id: "sep", separator: true });
        const list = out.concat(running);
        list.push({ id: "sep2", separator: true });
        list.push({ id: "trash", name: "Trash", trash: true, windows: [] });
        return list;
    }
    property bool trashFull: false
    Process {
        id: trashProbe
        command: ["sh", "-c", "[ -n \"$(ls -A \"$HOME/.local/share/Trash/files\" 2>/dev/null | head -n1)\" ] && echo full || echo empty"]
        stdout: StdioCollector { onStreamFinished: dock.trashFull = text.trim() === "full" }
    }
    Timer { interval: 3000; running: Settings.dockEnabled; repeat: true; triggeredOnStart: true; onTriggered: if (!trashProbe.running) trashProbe.running = true }

    function focusWindow(t) { Hyprland.dispatch('hl.dsp.focus({ window = "address:0x' + String(t.address).replace(/^0x/, "") + '" })'); }
    function quitApp(g) { for (const t of g.windows) Hyprland.dispatch('hl.dsp.window.close({ window = "address:0x' + String(t.address).replace(/^0x/, "") + '" })'); }
    function toggleKeep(g) {
        const l = Settings.dockApps.filter(i => i !== g.id);
        if (!g.pinned) l.push(g.id);
        Settings.set("dock.apps", l);
    }

    Variants {
        model: Settings.dockEnabled ? (Settings.dockAllScreens ? Quickshell.screens : [Quickshell.screens[0]]) : []

        PanelWindow {
            id: w
            required property var modelData
            screen: modelData
            readonly property real thick: dock.icon * dock.zoom + 34       // pill + room for the magnified icons
            readonly property real menuRoom: 330
            // a strip along the chosen edge, full length; only the pill (and an open menu) takes clicks (mask)
            anchors { bottom: true; top: Settings.dockPosition !== "bottom"; left: Settings.dockPosition !== "right"; right: Settings.dockPosition !== "left" }
            implicitWidth: dock.horizontal ? 0 : thick + menuRoom
            implicitHeight: dock.horizontal ? thick + menuRoom : 0
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "ishell-dock"
            WlrLayershell.layer: WlrLayer.Top
            mask: Region { item: pill; Region { item: menuHolder } }

            property var menuFor: null          // the tile whose right-click menu is open
            property real menuPos: 0            // its position along the Dock
            property bool trashArmed: false

            // click outside the menu closes it
            MouseArea { anchors.fill: parent; enabled: w.menuFor !== null; z: -1; onPressed: w.menuFor = null }

            Rectangle {
                id: pill
                readonly property real pad: 8
                width: dock.horizontal ? flow.implicitW + pad * 2 : dock.icon + pad * 2 + 4
                height: dock.horizontal ? dock.icon + pad * 2 + 4 : flow.implicitH + pad * 2
                radius: 20
                color: Theme.glass
                border.width: 1; border.color: Theme.glassEdge
                x: dock.horizontal ? (parent.width - width) / 2 : (Settings.dockPosition === "left" ? 8 : parent.width - width - 8)
                y: dock.horizontal ? parent.height - height - 8 : (parent.height - height) / 2
                Behavior on width { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
                Behavior on height { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

                MouseArea {
                    id: hover
                    anchors.fill: parent; anchors.margins: -(dock.icon * dock.zoom)
                    hoverEnabled: true; acceptedButtons: Qt.NoButton
                    property real mp: -1000      // pointer along the Dock, in pill coordinates; far away when outside
                    onPositionChanged: mouse => { mp = (dock.horizontal ? mouse.x : mouse.y) - dock.icon * dock.zoom; }
                    onExited: mp = -1000
                }

                Flow {
                    id: flow
                    x: pill.pad + 2; y: pill.pad + 2
                    flow: dock.horizontal ? Flow.LeftToRight : Flow.TopToBottom
                    spacing: 4
                    readonly property real implicitW: childrenRect.width
                    readonly property real implicitH: childrenRect.height
                    width: dock.horizontal ? 4000 : dock.icon
                    height: dock.horizontal ? dock.icon : 4000

                    Repeater {
                        model: dock.tiles
                        delegate: Item {
                            id: tile
                            required property var modelData
                            required property int index
                            readonly property bool sep: modelData.separator === true
                            // cosine magnification around the pointer
                            readonly property real centre: (dock.horizontal ? x : y) + (dock.horizontal ? width : height) / 2
                            readonly property real dist: Math.abs(hover.mp - (pill.pad + 2 + centre)) / dock.icon
                            readonly property real k: sep || !Settings.dockMagnification || hover.mp < -500 ? 0 : (dist < 2.2 ? (Math.cos(dist / 2.2 * Math.PI) + 1) / 2 : 0)
                            readonly property real sz: dock.icon * (1 + (dock.zoom - 1) * k)
                            property real bounce: 0
                            width: dock.horizontal ? (sep ? 8 : sz) : dock.icon
                            height: dock.horizontal ? dock.icon : (sep ? 8 : sz)
                            Behavior on width { enabled: !tile.sep; NumberAnimation { duration: 60 } }
                            Behavior on height { enabled: !tile.sep; NumberAnimation { duration: 60 } }

                            Rectangle {   // separator
                                visible: tile.sep
                                anchors.centerIn: parent
                                width: dock.horizontal ? 1 : dock.icon * 0.7; height: dock.horizontal ? dock.icon * 0.7 : 1
                                color: Theme.hairline
                            }
                            Image {
                                id: img
                                visible: !tile.sep
                                width: tile.sz; height: tile.sz
                                // grows from the Dock's edge (bottom / left / right)
                                x: dock.horizontal ? 0 : (Settings.dockPosition === "left" ? 0 : parent.width - width)
                                y: dock.horizontal ? parent.height - height - tile.bounce : 0
                                source: tile.sep ? "" : tile.modelData.trash
                                    ? Quickshell.iconPath(dock.trashFull ? "user-trash-full" : "user-trash", "user-trash")
                                    : Quickshell.iconPath(tile.modelData.icon || "", "application-x-executable")
                                sourceSize: Qt.size(Math.round(dock.icon * dock.zoom * 2), Math.round(dock.icon * dock.zoom * 2))
                                fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
                            }
                            // running indicator
                            Rectangle {
                                visible: !tile.sep && !!tile.modelData.windows && tile.modelData.windows.length > 0
                                width: 4; height: 4; radius: 2; color: Theme.fg; opacity: 0.8
                                x: dock.horizontal ? (parent.width - width) / 2 : (Settings.dockPosition === "left" ? -6 : parent.width + 2)
                                y: dock.horizontal ? parent.height + 3 : (parent.height - height) / 2
                            }
                            SequentialAnimation {
                                id: bounceAnim
                                NumberAnimation { target: tile; property: "bounce"; to: 16; duration: 180; easing.type: Easing.OutQuad }
                                NumberAnimation { target: tile; property: "bounce"; to: 0; duration: 220; easing.type: Easing.InQuad }
                                NumberAnimation { target: tile; property: "bounce"; to: 12; duration: 150; easing.type: Easing.OutQuad }
                                NumberAnimation { target: tile; property: "bounce"; to: 0; duration: 180; easing.type: Easing.InQuad }
                            }
                            MouseArea {
                                anchors.fill: parent; enabled: !tile.sep
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                onClicked: mouse => {
                                    const g = tile.modelData;
                                    if (mouse.button === Qt.RightButton) {
                                        w.trashArmed = false;
                                        w.menuFor = g;
                                        w.menuPos = (dock.horizontal ? pill.x + flow.x + tile.x + tile.width / 2 : pill.y + flow.y + tile.y + tile.height / 2);
                                        return;
                                    }
                                    w.menuFor = null;
                                    if (g.trash) Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.local/share/Trash/files"]);
                                    else if (g.windows.length > 0) dock.focusWindow(g.windows[0]);
                                    else if (g.entry) { g.entry.execute(); bounceAnim.start(); }
                                }
                            }
                        }
                    }
                }
            }

            // ---- tooltip-less context menu, drawn on the room above / beside the pill
            Item {
                id: menuHolder
                visible: w.menuFor !== null
                width: visible ? menuCol.width : 0; height: visible ? menuCol.height : 0
                x: dock.horizontal ? Math.max(6, Math.min(w.width - width - 6, w.menuPos - width / 2))
                   : (Settings.dockPosition === "left" ? pill.x + pill.width + 10 : pill.x - width - 10)
                y: dock.horizontal ? pill.y - height - 10 : Math.max(6, Math.min(w.height - height - 6, w.menuPos - height / 2))
                Rectangle {
                    anchors.fill: parent; radius: 12; color: Theme.dark ? Qt.rgba(0.12, 0.12, 0.13, 0.92) : Qt.rgba(0.97, 0.97, 0.98, 0.94)
                    border.width: 1; border.color: Theme.glassEdge
                }
                Column {
                    id: menuCol
                    width: 220
                    padding: 5
                    // a row of the menu
                    component Row_: Item {
                        property string text: ""
                        property bool head: false
                        property bool danger: false
                        signal triggered()
                        width: 210; height: head ? 22 : 24
                        Rectangle { anchors.fill: parent; radius: 7; visible: !head && ma.containsMouse; color: danger ? Theme.red : Theme.menuHover }
                        Text {
                            x: 10; width: parent.width - 20; anchors.verticalCenter: parent.verticalCenter
                            text: parent.text; elide: Text.ElideRight
                            color: head ? Theme.fgDim : (ma.containsMouse ? "white" : Theme.menuText)
                            font.family: Theme.fontFamily; font.pixelSize: head ? 11 : 13; font.weight: head ? Font.DemiBold : Font.Medium
                        }
                        MouseArea { id: ma; anchors.fill: parent; enabled: !head; hoverEnabled: true; onClicked: parent.triggered() }
                    }
                    // windows of the app
                    Repeater {
                        model: w.menuFor && w.menuFor.windows ? w.menuFor.windows : []
                        delegate: Row_ {
                            required property var modelData
                            text: modelData.title || "Window"
                            onTriggered: { dock.focusWindow(modelData); w.menuFor = null; }
                        }
                    }
                    Row_ { visible: !!w.menuFor && !w.menuFor.trash; text: w.menuFor && w.menuFor.windows && w.menuFor.windows.length ? "New Window" : "Open"
                           onTriggered: { if (w.menuFor.entry) w.menuFor.entry.execute(); w.menuFor = null; } }
                    Row_ { visible: !!w.menuFor && !w.menuFor.trash; text: w.menuFor && w.menuFor.pinned ? "Remove from Dock" : "Keep in Dock"
                           onTriggered: { dock.toggleKeep(w.menuFor); w.menuFor = null; } }
                    Row_ { visible: !!w.menuFor && !w.menuFor.trash && !!w.menuFor.windows && w.menuFor.windows.length > 0; text: "Quit"
                           onTriggered: { dock.quitApp(w.menuFor); w.menuFor = null; } }
                    Row_ { visible: !!w.menuFor && !!w.menuFor.trash; text: "Open Trash"
                           onTriggered: { Quickshell.execDetached(["xdg-open", Quickshell.env("HOME") + "/.local/share/Trash/files"]); w.menuFor = null; } }
                    Row_ { visible: !!w.menuFor && !!w.menuFor.trash; danger: w.trashArmed; text: w.trashArmed ? "Click again to empty" : "Empty Trash"
                           onTriggered: { if (!w.trashArmed) { w.trashArmed = true; return; } Quickshell.execDetached(["gio", "trash", "--empty"]); w.trashArmed = false; w.menuFor = null; } }
                }
            }
        }
    }
}
