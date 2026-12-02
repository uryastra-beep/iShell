import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "../"

// Mission Control (F3): the workspaces of this monitor along the top and, below, a live thumbnail of every window on the
// current workspace. Click a thumbnail to jump to that window, a workspace to switch to it. Esc or a click on the
// background closes it. Opened by F3 or `qs -p <iShell> ipc call mission toggle`.
Scope {
    IpcHandler {
        target: "mission"
        function toggle(): void { Sys.toggleMission(); }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: w
            required property var modelData
            screen: modelData
            readonly property var mon: Hyprland.monitorFor(w.screen)
            readonly property bool mine: Hyprland.focusedMonitor !== null && mon === Hyprland.focusedMonitor
            visible: Sys.missionOpen && mine
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "ishell-popup"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            readonly property var activeWs: mon ? mon.activeWorkspace : null
            // workspaces of this monitor that exist (have windows) plus the active one
            readonly property var spaces: {
                const out = [];
                if (!mon) return out;
                for (const ws of Hyprland.workspaces.values)
                    if (ws.monitor === mon && ws.id > 0 && (ws.toplevels.values.length > 0 || (activeWs && ws.id === activeWs.id))) out.push(ws);
                out.sort((a, b) => a.id - b.id);
                return out;
            }
            readonly property var wins: {
                const out = [];
                if (!activeWs) return out;
                for (const t of Hyprland.toplevels.values)
                    if (t.workspace && t.workspace.id === activeWs.id && t.wayland) out.push(t);
                return out;
            }
            function focusWindow(t) {
                Sys.missionOpen = false;
                Hyprland.dispatch('hl.dsp.focus({ window = "address:0x' + String(t.address).replace(/^0x/, "") + '" })');
            }
            // the first desktop number that does not exist yet (Mission Control's "+")
            function addSpace() {
                const used = {};
                for (const ws of Hyprland.workspaces.values) used[ws.id] = true;
                let n = 1;
                while (used[n]) n++;
                Sys.missionOpen = false;
                Hyprland.dispatch('hl.dsp.focus({ workspace = ' + n + ' })');
            }
            function closeWindow(t) { Hyprland.dispatch('hl.dsp.window.close({ window = "address:0x' + String(t.address).replace(/^0x/, "") + '" })'); }
            function goSpace(ws) {
                Sys.missionOpen = false;
                Hyprland.dispatch('hl.dsp.focus({ workspace = ' + ws.id + ' })');
            }
            onVisibleChanged: if (visible) { keys.forceActiveFocus(); Hyprland.refreshToplevels(); Hyprland.refreshWorkspaces(); }

            Item {
                id: keys
                anchors.fill: parent
                focus: true
                Keys.onEscapePressed: Sys.missionOpen = false

                opacity: w.visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }

                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.26) }   // macOS 27: the wallpaper stays visible
                Rectangle {   // the Spaces bar across the top, a frosted band like Golden Gate's
                    id: band
                    width: parent.width; height: 140
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.20) }
                        GradientStop { position: 1; color: Qt.rgba(1, 1, 1, 0.12) }
                    }
                    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: Qt.rgba(1, 1, 1, 0.16) }
                }
                MouseArea { anchors.fill: parent; onClicked: Sys.missionOpen = false }

                // spaces
                Row {
                    id: spaceRow
                    anchors.horizontalCenter: parent.horizontalCenter; y: 20; spacing: 16
                    Repeater {
                        model: w.spaces
                        delegate: Item {
                            id: sp
                            required property var modelData
                            readonly property bool on: w.activeWs !== null && modelData.id === w.activeWs.id
                            width: 176; height: 118
                            Rectangle {
                                id: tile
                                width: 176; height: 99; radius: 8; clip: true
                                color: Qt.rgba(1, 1, 1, 0.10)
                                border.width: sp.on ? 3 : 1; border.color: sp.on ? Theme.blue : Qt.rgba(1, 1, 1, 0.22)
                                Image {
                                    anchors.fill: parent; anchors.margins: sp.on ? 3 : 1
                                    source: Settings.wallpaperSource !== "" && Settings.wallpaperSource.indexOf("builtin:") !== 0 && Settings.wallpaperSource.indexOf("plugin:") !== 0 ? "file://" + Settings.wallpaperSource : ""
                                    sourceSize.width: 340; fillMode: Image.PreserveAspectCrop; asynchronous: true
                                }
                                // the desktop's windows, drawn where they sit on the screen
                                Repeater {
                                    model: Hyprland.toplevels.values.filter(t => t.workspace && t.workspace.id === sp.modelData.id)
                                    delegate: Rectangle {
                                        required property var modelData
                                        readonly property var o: modelData.lastIpcObject || ({})
                                        readonly property real k: w.mon && w.mon.width > 0 ? tile.width / (w.mon.width / (w.mon.scale || 1)) : 0.1
                                        x: ((o.at ? o.at[0] : 0) - (w.mon ? w.mon.x : 0)) * k
                                        y: ((o.at ? o.at[1] : 0) - (w.mon ? w.mon.y : 0)) * k
                                        width: Math.max(6, (o.size ? o.size[0] : 100) * k); height: Math.max(5, (o.size ? o.size[1] : 80) * k)
                                        radius: 2; color: Qt.rgba(1, 1, 1, 0.55); border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.25)
                                    }
                                }
                                MouseArea { anchors.fill: parent; onClicked: w.goSpace(sp.modelData) }
                            }
                            Text {
                                y: 103; width: parent.width; horizontalAlignment: Text.AlignHCenter
                                text: "Desktop " + sp.modelData.id; color: "white"
                                font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.Medium
                            }
                        }
                    }
                }

                // "+": a new desktop, a plain plus at the right edge like macOS
                Item {
                    visible: w.spaces.length < 10
                    x: parent.width - 72; y: 20 + 99 / 2 - 22
                    width: 44; height: 44
                    Image { anchors.centerIn: parent; width: 24; height: 24; source: Qt.resolvedUrl("../assets/sf/plus.svg"); sourceSize: Qt.size(48, 48); opacity: plusMa.containsMouse ? 1 : 0.7 }
                    MouseArea { id: plusMa; anchors.fill: parent; hoverEnabled: true; onClicked: w.addSpace() }
                }

                // windows of the current workspace
                Item {
                    id: area
                    anchors { left: parent.left; right: parent.right; top: parent.top; bottom: parent.bottom
                              leftMargin: 60; rightMargin: 60; topMargin: 160; bottomMargin: 60 }
                    readonly property int n: w.wins.length
                    readonly property int cols: n <= 1 ? 1 : n <= 4 ? 2 : n <= 9 ? 3 : 4
                    readonly property int rows: Math.max(1, Math.ceil(n / cols))
                    readonly property real cw: width / cols
                    readonly property real ch: height / rows
                    Repeater {
                        model: w.wins
                        delegate: Item {
                            id: th
                            required property var modelData
                            required property int index
                            x: (index % area.cols) * area.cw; y: Math.floor(index / area.cols) * area.ch
                            width: area.cw; height: area.ch
                            Item {   // the cell, minus the title line and padding
                                id: box
                                anchors { fill: parent; margins: 14; bottomMargin: 34 }
                                ScreencopyView {
                                    id: sv
                                    live: true
                                    captureSource: th.modelData.wayland
                                    width: implicitWidth; height: implicitHeight
                                    anchors.centerIn: parent
                                    scale: implicitWidth > 0 ? Math.min(box.width / implicitWidth, box.height / implicitHeight, 1) : 1
                                    visible: hasContent
                                    // a hover lifts the thumbnail like macOS
                                    transform: Scale { origin.x: sv.width / 2; origin.y: sv.height / 2; xScale: tm.containsMouse ? 1.03 : 1; yScale: tm.containsMouse ? 1.03 : 1 }
                                }
                                // while the first frame is not in
                                Rectangle {
                                    anchors.centerIn: parent; width: box.width * 0.6; height: box.height * 0.6; radius: 10
                                    visible: !sv.hasContent; color: Qt.rgba(1, 1, 1, 0.10)
                                }
                                MouseArea { id: tm; anchors.fill: parent; hoverEnabled: true; onClicked: w.focusWindow(th.modelData) }
                                // hover: the close button, like macOS's red dot
                                Rectangle {
                                    visible: tm.containsMouse || xm.containsMouse
                                    x: Math.max(0, (box.width - sv.width * sv.scale) / 2) - 6; y: Math.max(0, (box.height - sv.height * sv.scale) / 2) - 6
                                    width: 22; height: 22; radius: 11; color: xm.containsMouse ? "#ff5f57" : Qt.rgba(0, 0, 0, 0.6)
                                    Text { anchors.centerIn: parent; text: "\u2715"; color: "white"; font.pixelSize: 11; font.weight: Font.Bold }
                                    MouseArea { id: xm; anchors.fill: parent; hoverEnabled: true; onClicked: w.closeWindow(th.modelData) }
                                }
                            }
                            Text {
                                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 8 }
                                width: parent.width - 40; horizontalAlignment: Text.AlignHCenter
                                text: th.modelData.title || (th.modelData.wayland ? th.modelData.wayland.appId : "")
                                elide: Text.ElideRight; color: "white"
                                font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium
                                opacity: tm.containsMouse ? 1 : 0
                                Behavior on opacity { NumberAnimation { duration: 120 } }
                            }
                        }
                    }
                    Text {
                        visible: area.n === 0; anchors.centerIn: parent
                        text: "No windows on this desktop"; color: Qt.rgba(1, 1, 1, 0.7)
                        font.family: Theme.fontFamily; font.pixelSize: 16
                    }
                }
            }
        }
    }
}
