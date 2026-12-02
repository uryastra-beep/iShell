import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"
import "../components"

// macOS banners: new notifications slide in at the top right of the focused display, under the
// menu bar, newest on top. They leave after Settings.notifSeconds (hovering holds them); critical
// ones are alerts and stay until closed. Everything stays in Notification Center afterwards.
// The window is only as big as the banners, so the rest of the screen keeps its clicks.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property var modelData
        screen: modelData

        readonly property bool focusedScreen: {
            const m = Hyprland.focusedMonitor;
            return !m || m.name === modelData.name;
        }

        anchors { top: true; right: true }
        margins.top: Theme.menuBarHeight + (Settings.menuBarStyle === "glass" ? 8 : 0) + 2
        margins.right: 4
        implicitWidth: 344 + 16
        implicitHeight: Math.max(1, list.contentHeight + 16)
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        visible: focusedScreen && (bannerModel.count > 0 || leaving.running)
        WlrLayershell.namespace: "ishell-notifications"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

        // keys of the banners on screen, kept in a ListModel so they can slide in and out
        ListModel { id: bannerModel; onCountChanged: if (count === 0) leaving.restart() }
        Timer { id: leaving; interval: 260 }   // lets the last banner slide out before the window goes
        function sync() {
            const want = win.focusedScreen ? Notifs.banners : [];
            for (let i = bannerModel.count - 1; i >= 0; i--)
                if (want.indexOf(bannerModel.get(i).key) < 0) bannerModel.remove(i);
            for (let j = want.length - 1; j >= 0; j--) {
                let found = false;
                for (let i = 0; i < bannerModel.count; i++) if (bannerModel.get(i).key === want[j]) { found = true; break; }
                if (!found) bannerModel.insert(0, { key: want[j] });
            }
        }
        Connections { target: Notifs; function onBannersChanged() { win.sync(); } }
        onFocusedScreenChanged: sync()
        Component.onCompleted: sync()

        ListView {
            id: list
            x: 8; y: 8
            width: 344
            height: contentHeight
            interactive: false
            spacing: 16
            model: bannerModel

            add: Transition {
                NumberAnimation { property: "x"; from: 360; to: 0; duration: 260; easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
            }
            remove: Transition {
                NumberAnimation { property: "x"; to: 360; duration: 220; easing.type: Easing.InCubic }
                NumberAnimation { property: "opacity"; to: 0; duration: 200 }
            }
            displaced: Transition {
                NumberAnimation { properties: "x,y"; duration: 220; easing.type: Easing.OutCubic }
            }

            delegate: NotificationCard {
                id: card
                required property int key
                width: 344
                autoShow: false
                shown: true
                entry: Notifs.entry(key)
                bodyLines: 3

                onClicked: Notifs.activate(key)
                onCloseClicked: Notifs.hideBanner(key)
                onAction: id => Notifs.invoke(key, id)

                Timer {
                    // alerts (critical) wait for you; hovering holds a banner and gives it its time back
                    interval: Settings.notifSeconds * 1000
                    running: card.entry !== null && !card.entry.urgent && !card.hovered
                    onTriggered: Notifs.hideBanner(card.key)
                }
            }
        }
    }
}
