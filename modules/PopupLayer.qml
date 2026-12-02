import QtQuick
import Quickshell
import Quickshell.Wayland
import "../"
import "menus"

// Hosts the menu opened from the bar (the clock opens Notification Center), one per screen. It only exists on screen while a menu is open:
// a transparent layer under the bar (the bar stays clickable) that closes the menu when you click
// anywhere outside it. The glass blur comes from the "ishell-popup" rule in hypr/ishell.lua.
PanelWindow {
    id: layer

    property string menu: ""        // "", apple, app, wifi, battery, control, clock
    property real anchorX: 0        // left edge and width of the bar button that opened it
    property real anchorW: 0
    property int barHeight: Theme.menuBarHeight
    property string appName: ""
    property bool hasWindow: true
    signal closeRequested()
    signal menuRequested(string name)

    anchors { top: true; left: true; right: true; bottom: true }
    margins.top: barHeight
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: menu !== ""
    WlrLayershell.namespace: "ishell-popup"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property bool rightAligned: ["wifi", "bluetooth", "battery", "control", "clock", "tray"].indexOf(menu) >= 0
    readonly property real itemH: host.item ? host.item.height : 0
    readonly property real itemW: host.item ? host.item.width : 0

    // Real glass: capture the screen while a menu is open and hand it to the panel's lens shader.
    ScreencopyView {
        id: snap
        captureSource: layer.visible ? layer.screen : null
        // a single frame, taken when the menu opens while the panel is still invisible; a live capture
        // would include the panel itself and the glass would reflect its own contents
        live: false
        onHasContentChanged: if (hasContent) backdropTex.scheduleUpdate()
        width: layer.screen ? layer.screen.width : 0
        height: layer.screen ? layer.screen.height : 0
    }
    ShaderEffectSource {
        id: backdropTex
        sourceItem: snap
        hideSource: true
        live: false
        visible: false
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: layer.closeRequested()
    }

    Loader {
        id: host
        y: 2
        x: layer.menu === "clock" ? layer.width - layer.itemW   // Notification Center hugs the right edge
            : layer.rightAligned
            ? Math.max(8, Math.min(layer.width - layer.itemW - 8, layer.anchorX + layer.anchorW - layer.itemW))
            : Math.max(8, Math.min(layer.width - layer.itemW - 8, layer.anchorX))
        onLoaded: {
            if (!item) return;
            item.backdrop = Qt.binding(() => snap.hasContent ? backdropTex : null);
            item.screenSize = Qt.binding(() => Qt.vector2d(layer.screen ? layer.screen.width : 1920, layer.screen ? layer.screen.height : 1080));
            item.origin = Qt.binding(() => Qt.vector2d(host.x, layer.barHeight + host.y));
            if (layer.menu === "tray") item.hostWindow = layer;
            // File, Edit, View... share one component, so the Loader does not reload it when the menu changes:
            // `which` has to follow the open menu by binding
            if (layer.menu.indexOf("f_") === 0) item.which = Qt.binding(() => layer.menu.substring(2));
        }
        sourceComponent: ({ apple: cApple, app: cApp, wifi: cWifi, bluetooth: cBluetooth, battery: cBattery, control: Settings.controlLayout === "iphone" ? cControl : cControlMac, clock: cClock,
            tray: cTray, f_file: cFinder, f_edit: cFinder, f_view: cFinder, f_go: cFinder, f_window: cFinder, f_help: cFinder })[layer.menu] || null
    }
    Connections {
        target: host.item
        function onDone() { layer.closeRequested(); }
        function onRequest(name) { layer.menuRequested(name); }
    }

    Component { id: cApple; AppleMenu {} }
    Component { id: cApp; WindowMenu { appName: layer.appName; hasWindow: layer.hasWindow } }
    Component { id: cWifi; WifiMenu {} }
    Component { id: cBluetooth; BluetoothMenu {} }
    Component { id: cBattery; BatteryMenu {} }
    Component { id: cControl; ControlCenter {} }
    Component { id: cControlMac; ControlCenterMac {} }
    Component { id: cClock; NotificationCenter {} }
    Component { id: cFinder; FinderMenu {} }
    Component { id: cTray; TrayMenu {} }
}
