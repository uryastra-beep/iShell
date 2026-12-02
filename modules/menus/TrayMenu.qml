import QtQuick
import Quickshell
import QtQuick.Effects
import Quickshell.Hyprland
import Quickshell.Services.SystemTray
import "../../"
import "../../components"

// The system tray, in one dropdown: the status icons that apps register (Spotify, Steam, KDE Connect...).
// Left click = the app's main action, right click = its own menu, middle click = its secondary action.
GlassPanel {
    id: m
    width: 4 * 46 + 2 * pad
    property var hostWindow: null            // the popup window (set by PopupLayer): native menus open relative to it
    property string hoverTitle: ""

    // windows sent away with the yellow button (workspace "special:minimized"): greyed out, click to bring them back
    readonly property var minimized: {
        const out = [];
        if (!Settings.yellowToTray) return out;
        for (const t of Hyprland.toplevels.values)
            if (t.workspace && t.workspace.name === "special:minimized") out.push(t);
        return out;
    }
    function iconOf(t) {
        const id = t.wayland ? (t.wayland.appId || "") : "";
        const e = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id);
        return e && e.icon ? (e.icon.charAt(0) === "/" ? "file://" + e.icon : Quickshell.iconPath(e.icon, "application-x-executable")) : Quickshell.iconPath("application-x-executable", true);
    }
    signal done()

    Column {
        width: parent.width
        spacing: 4
        Flow {
            width: parent.width
            Repeater {
                model: SystemTray.items
                delegate: Item {
                    id: cell
                    required property var modelData
                    width: 46; height: 46
                    Rectangle {
                        anchors.fill: parent; anchors.margins: 2; radius: 10
                        color: ma.containsMouse ? Theme.hover : "transparent"
                    }
                    Image {
                        anchors.centerIn: parent; width: 28; height: 28
                        source: cell.modelData.icon
                        sourceSize: Qt.size(56, 56); fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
                    }
                    MouseArea {
                        id: ma
                        anchors.fill: parent; hoverEnabled: true
                        acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
                        onContainsMouseChanged: m.hoverTitle = containsMouse ? (cell.modelData.tooltipTitle || cell.modelData.title || cell.modelData.id) : ""
                        onClicked: mouse => {
                            if (mouse.button === Qt.RightButton || cell.modelData.onlyMenu) {
                                if (cell.modelData.hasMenu && m.hostWindow) {
                                    const p = cell.mapToItem(null, cell.width / 2, cell.height);
                                    cell.modelData.display(m.hostWindow, p.x, p.y);
                                }
                            } else if (mouse.button === Qt.MiddleButton) {
                                cell.modelData.secondaryActivate();
                                m.done();
                            } else {
                                cell.modelData.activate();
                                m.done();
                            }
                        }
                        onWheel: wheel => cell.modelData.scroll(wheel.angleDelta.y, false)
                    }
                }
            }
        }
        Rectangle { visible: m.minimized.length > 0 && SystemTray.items.values.length > 0; width: parent.width; height: 1; color: Theme.hairline }
        Flow {
            visible: m.minimized.length > 0
            width: parent.width
            Repeater {
                model: m.minimized
                delegate: Item {
                    id: mc
                    required property var modelData
                    width: 46; height: 46
                    Rectangle { anchors.fill: parent; anchors.margins: 2; radius: 10; color: mma.containsMouse ? Theme.hover : "transparent" }
                    Image {
                        id: gimg
                        anchors.centerIn: parent; width: 28; height: 28
                        source: m.iconOf(mc.modelData); sourceSize: Qt.size(56, 56); fillMode: Image.PreserveAspectFit; visible: false
                    }
                    MultiEffect { anchors.fill: gimg; source: gimg; saturation: -1.0; brightness: -0.12; opacity: 0.8 }
                    MouseArea {
                        id: mma; anchors.fill: parent; hoverEnabled: true
                        onContainsMouseChanged: m.hoverTitle = containsMouse ? ((mc.modelData.title || (mc.modelData.wayland ? mc.modelData.wayland.appId : "")) + "  (hidden)") : ""
                        onClicked: {
                            Quickshell.execDetached(["python3", "-I", Quickshell.env("HOME") + "/scripts/genie-restore.py", "0x" + String(mc.modelData.address).replace(/^0x/, "")]);
                            m.done();
                        }
                    }
                }
            }
        }
        Text {
            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
            text: SystemTray.items.values.length === 0 && m.minimized.length === 0 ? "No status icons" : (m.hoverTitle !== "" ? m.hoverTitle : " ")
            color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 11
        }
    }
}
