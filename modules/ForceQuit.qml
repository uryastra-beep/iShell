import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io
import "../"

// "Force Quit Applications" (Apple menu, ⌥⌘⎋): a small window listing the open apps, one per Hyprland client;
// pick one and press Force Quit to kill its process (SIGKILL). `qs -p <iShell> ipc call forcequit toggle` opens it.
Scope {
    IpcHandler {
        target: "forcequit"
        function toggle(): void { Sys.forceQuitOpen = !Sys.forceQuitOpen; }
    }

    PanelWindow {
        id: w
        visible: Sys.forceQuitOpen
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "ishell-popup"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

        // one row per app (client): name = window class, pid from hyprctl
        readonly property var apps: {
            const out = [];
            for (const t of Hyprland.toplevels.values) {
                const o = t.lastIpcObject || {};
                if (!o.pid || o.pid <= 0) continue;
                out.push({ pid: o.pid, name: o.class || o.initialClass || t.title || "?", title: t.title || "" });
            }
            // one row per process
            const seen = {}, res = [];
            for (const a of out) if (!seen[a.pid]) { seen[a.pid] = true; res.push(a); }
            return res;
        }
        property int sel: -1
        readonly property var selected: sel >= 0 && sel < apps.length ? apps[sel] : null
        function close() { Sys.forceQuitOpen = false; sel = -1; }
        function kill() {
            if (!selected) return;
            Sys.run(["kill", "-9", String(selected.pid)]);
            sel = -1;
        }
        onVisibleChanged: if (visible) { sel = -1; keys.forceActiveFocus(); Hyprland.refreshToplevels(); }

        Item {
            id: keys
            anchors.fill: parent
            focus: true
            Keys.onEscapePressed: w.close()
            Keys.onReturnPressed: w.kill()
            Keys.onUpPressed: w.sel = Math.max(0, w.sel - 1)
            Keys.onDownPressed: w.sel = Math.min(w.apps.length - 1, w.sel + 1)
            opacity: w.visible ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: Theme.normal } }

            MouseArea { anchors.fill: parent; onClicked: w.close() }

            // the window: 260 x 320 like macOS's Force Quit panel, centred
            Rectangle {
                id: win
                anchors.centerIn: parent
                width: 300; height: 350; radius: 12
                color: Theme.dark ? "#2a2a2c" : "#f2f2f4"
                border.width: 1; border.color: Theme.hairline
                MouseArea { anchors.fill: parent }

                Row {   // traffic light: only close is live
                    x: 14; y: 13; spacing: 8
                    Rectangle { width: 12; height: 12; radius: 6; color: "#ff5f57"
                        MouseArea { anchors.fill: parent; onClicked: w.close() } }
                    Rectangle { width: 12; height: 12; radius: 6; color: Theme.dark ? "#4a4a4c" : "#d0d0d2" }
                    Rectangle { width: 12; height: 12; radius: 6; color: Theme.dark ? "#4a4a4c" : "#d0d0d2" }
                }
                Text {
                    x: 16; y: 40; width: parent.width - 32; wrapMode: Text.WordWrap
                    text: I18n.tr("If an app doesn't respond, select its name and click Force Quit.")
                    color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 13
                }
                Rectangle {
                    x: 16; y: 82; width: parent.width - 32; height: parent.height - 82 - 58; radius: 8; clip: true
                    color: Theme.dark ? "#1e1e20" : "#ffffff"
                    border.width: 1; border.color: Theme.hairline
                    ListView {
                        anchors { fill: parent; margins: 4 }
                        model: w.apps
                        spacing: 0
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            width: ListView.view.width; height: 26; radius: 6
                            color: w.sel === index ? Theme.menuHover : "transparent"
                            Text {
                                anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                                text: modelData.name; elide: Text.ElideRight
                                color: w.sel === index ? "white" : Theme.fg
                                font.family: Theme.fontFamily; font.pixelSize: 13
                            }
                            MouseArea { anchors.fill: parent; onClicked: w.sel = index }
                        }
                    }
                }
                Rectangle {   // the Force Quit button (macOS: a blue pill, grey while nothing is selected)
                    anchors { right: parent.right; rightMargin: 16; bottom: parent.bottom; bottomMargin: 16 }
                    width: 96; height: 24; radius: 12
                    color: w.selected ? Theme.blue : (Theme.dark ? "#48484a" : "#dcdce0")
                    Text { anchors.centerIn: parent; text: I18n.tr("Force Quit")
                           color: w.selected ? "white" : Theme.menuDisabled
                           font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium }
                    MouseArea { anchors.fill: parent; enabled: w.selected !== null; onClicked: w.kill() }
                }
            }
        }
    }
}
