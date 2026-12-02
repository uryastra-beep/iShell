import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"

// Launchpad (F4): every app on a blurred screen, with a search pill at the top, like macOS.
// Opened by F4 or `qs -p <iShell> ipc call launchpad toggle`.
Scope {
    IpcHandler {
        target: "launchpad"
        function toggle(): void { Sys.toggleLaunchpad(); }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: w
            required property var modelData
            screen: modelData
            readonly property bool mine: Hyprland.focusedMonitor !== null && Hyprland.monitorFor(w.screen) === Hyprland.focusedMonitor
            visible: Sys.launchpadOpen && mine
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "ishell-popup"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property string query: ""
            readonly property var apps: {
                const q = query.trim().toLowerCase();
                const list = DesktopEntries.applications.values.filter(a => a && !a.noDisplay
                    && (q === "" || ((a.name || "") + " " + (a.genericName || "")).toLowerCase().includes(q)));
                list.sort((a, b) => (a.name || "").localeCompare(b.name || ""));
                return list;
            }
            onVisibleChanged: if (visible) { query = ""; field.text = ""; field.forceActiveFocus(); }

            ScreencopyView {
                id: snap
                captureSource: w.visible ? w.screen : null
                live: false
                onHasContentChanged: if (hasContent) tex.scheduleUpdate()
                width: w.screen ? w.screen.width : 0
                height: w.screen ? w.screen.height : 0
            }
            ShaderEffectSource { id: tex; sourceItem: snap; hideSource: true; live: false; visible: false }

            Item {
                anchors.fill: parent
                opacity: w.visible ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 180 } }
                ShaderEffect {   // the screen, blurred
                    anchors.fill: parent
                    visible: snap.hasContent
                    property var src: tex
                    property real radius: 0
                    property real strength: 1.0
                    property real band: 10
                    property vector2d stretch: Qt.vector2d(1, 1)
                    property vector2d size: Qt.vector2d(width, height)
                    property vector2d origin: Qt.vector2d(0, 0)
                    property vector2d screen: Qt.vector2d(w.width, w.height)
                    fragmentShader: Qt.resolvedUrl("../shaders/frost.frag.qsb")
                }
                Rectangle { anchors.fill: parent; color: Qt.rgba(0, 0, 0, 0.38) }
                MouseArea { anchors.fill: parent; onClicked: Sys.launchpadOpen = false }

                // search pill
                Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter; y: 52
                    width: 260; height: 34; radius: 17
                    color: Qt.rgba(1, 1, 1, 0.16); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.20)
                    Image { x: 12; anchors.verticalCenter: parent.verticalCenter; width: 14; height: 14; opacity: 0.8
                        source: Qt.resolvedUrl("../assets/sf/magnifyingglass.svg"); sourceSize: Qt.size(32, 32) }
                    TextInput {
                        id: field
                        anchors { left: parent.left; leftMargin: 34; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        color: "white"; font.family: Theme.fontFamily; font.pixelSize: 15; clip: true; selectionColor: Theme.blue
                        onTextChanged: w.query = text
                        Keys.onPressed: e => {
                            if (e.key === Qt.Key_Escape) { Sys.launchpadOpen = false; e.accepted = true; }
                            else if ((e.key === Qt.Key_Return || e.key === Qt.Key_Enter) && w.apps.length > 0) { const a = w.apps[0]; Sys.launchpadOpen = false; a.execute(); e.accepted = true; }
                        }
                        Text { visible: field.text === ""; text: "Search"; color: Qt.rgba(1, 1, 1, 0.55); font: field.font }
                    }
                }

                // the grid: 7 columns, scrolls when there are more apps than fit
                GridView {
                    id: grid
                    readonly property int cols: Math.max(3, Math.min(7, Math.floor((parent.width - 120) / 150)))
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 120; height: parent.height - 170
                    width: cols * 150
                    cellWidth: 150; cellHeight: 142
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    model: w.apps
                    delegate: Item {
                        id: cell
                        required property var modelData
                        width: grid.cellWidth; height: grid.cellHeight
                        scale: ma.pressed ? 0.94 : 1
                        Behavior on scale { NumberAnimation { duration: 120 } }
                        Image {
                            anchors.horizontalCenter: parent.horizontalCenter; y: 8; width: 84; height: 84
                            source: Quickshell.iconPath(cell.modelData.icon, "application-x-executable")
                            sourceSize: Qt.size(168, 168); fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true; mipmap: true
                        }
                        Text {
                            anchors { horizontalCenter: parent.horizontalCenter; top: parent.top; topMargin: 98 }
                            width: parent.width - 16; horizontalAlignment: Text.AlignHCenter
                            text: cell.modelData.name; elide: Text.ElideRight; maximumLineCount: 1
                            color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.Medium
                            style: Text.Outline; styleColor: Qt.rgba(0, 0, 0, 0.45)
                        }
                        MouseArea { id: ma; anchors.fill: parent; onClicked: { Sys.launchpadOpen = false; cell.modelData.execute(); } }
                    }
                }
            }
        }
    }
}
