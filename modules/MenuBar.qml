import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Networking
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import Quickshell.Services.Pipewire
import "../"
import "../components"

// macOS-style menu bar: logo + active app on the left, then battery, Wi-Fi, Spotlight,
// Control Center, date/time and the privacy dot on the right. One bar per monitor.
// Three looks, chosen in ~/.config/ishell/settings.json (menuBar.style):
//   "transparent"  no fill, text straight on the wallpaper (the macOS references)
//   "opaque"       dark translucent strip with a hairline (the first version)
//   "glass"        floating Liquid Glass capsule: refracted rim, soft backdrop
// Phase 2-4: the Apple, app, Wi-Fi, battery and Control Center buttons open glass menus; the clock
// opens Notification Center
// (modules/PopupLayer.qml + modules/menus/). Spotlight waits for phase 6.
Scope {
    id: root

    readonly property string style: Settings.menuBarStyle
    readonly property bool glass: style === "glass"

    // ---------------------------------------------------------------- data
    SystemClock { id: clock; precision: SystemClock.Minutes }

    function activeAppName() {
        let id = "";
        const t = Hyprland.activeToplevel;
        if (t && t.wayland) id = t.wayland.appId || "";
        if (!id) {
            for (const x of Hyprland.toplevels.values)
                if (x.activated && x.wayland) { id = x.wayland.appId || ""; break; }
        }
        if (!id) return I18n.tr("Desktop");
        const e = DesktopEntries.byId(id) || DesktopEntries.heuristicLookup(id);
        if (e && e.name) return e.name;
        // no desktop entry: "com.anthropic.Claude" -> "Claude"
        const last = id.split(".").pop();
        return last.charAt(0).toUpperCase() + last.slice(1);
    }

    // iShell's Finder is the active app: its own menus (File, Edit, View, Go, Window, Help) follow the app name
    readonly property bool finderActive: {
        const t = Hyprland.activeToplevel;
        return t !== null && t !== undefined && t.wayland !== null && t.wayland !== undefined && t.wayland.appId === "com.ishell.finder";
    }

    // brightness of the wallpaper strip behind the bar -> dark or light bar text
    Process {
        id: luma
        command: ["python3", Quickshell.shellPath("scripts/wall-luma.py"), Settings.wallpaperSource]
        running: true
        stdout: StdioCollector { onStreamFinished: { const v = parseFloat(text); if (!isNaN(v)) Theme.barLuma = v; } }
    }
    Connections { target: Settings; function onWallpaperSourceChanged() { luma.running = false; luma.running = true; } }

    // windows hidden with the yellow button show up in the tray menu too
    readonly property int minimizedCount: {
        if (!Settings.yellowToTray) return 0;
        let n = 0;
        for (const t of Hyprland.toplevels.values) if (t.workspace && t.workspace.name === "special:minimized") n++;
        return n;
    }

    readonly property var battery: UPower.displayDevice
    readonly property bool hasBattery: battery.ready && battery.isLaptopBattery
    readonly property int batteryPct: hasBattery ? Math.round(battery.percentage * 100) : 0
    readonly property bool charging: hasBattery && battery.state === UPowerDeviceState.Charging
    function batterySvg() {
        if (charging) return "assets/sf/battery.100percent.bolt.svg";
        const p = batteryPct;
        return "assets/sf/bar-battery-" + (p > 87 ? "100" : p > 62 ? "75" : p > 37 ? "50" : p > 12 ? "25" : "0") + ".svg";
    }
    function batteryGlyph() {
        if (charging) return "\u{f0084}";                               // battery-charging
        const levels = ["\u{f007a}", "\u{f007b}", "\u{f007c}", "\u{f007d}", "\u{f007e}", "\u{f007f}", "\u{f0080}", "\u{f0081}", "\u{f0082}", "\u{f0079}"];
        return levels[Math.max(0, Math.min(9, Math.floor(batteryPct / 10.5)))];
    }

    // ---------------------------------------------------- privacy indicator
    // Microphone: an app stream reading from a real input device (a monitor of a speaker
    // output, as cava does, does not count). Camera: something has /dev/video* open.
    readonly property bool micActive: {
        for (const g of Pipewire.linkGroups.values) {
            const s = g.source, t = g.target;
            if (s && t && !s.isSink && !s.isStream && t.isStream && !t.isSink) return true;
        }
        return false;
    }
    property bool cameraActive: false
    // like macOS: only one dot at a time, the camera wins
    readonly property string privacy: cameraActive ? "camera" : micActive ? "mic" : ""

    Process {
        id: cameraProbe
        command: ["sh", "-c", "for d in /dev/video*; do [ -e \"$d\" ] && fuser \"$d\" >/dev/null 2>&1 && echo busy; done; true"]
        stdout: StdioCollector { onStreamFinished: root.cameraActive = this.text.indexOf("busy") >= 0 }
    }
    Timer {
        interval: 3000; running: true; repeat: true; triggeredOnStart: true
        onTriggered: { if (!cameraProbe.running) cameraProbe.running = true; }
    }

    // ------------------------------------------------- compositor blur rule
    // The glass interior is blurred by Hyprland; the rule lives in hypr/ishell.lua.
    Process {
        id: blurRule
        command: ["hyprctl", "eval", "dofile(" + JSON.stringify(Quickshell.shellPath("hypr/ishell.lua")) + ")"]
    }
    Component.onCompleted: { fsDebounce.start(); if (glass && Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) blurRule.running = true; }
    onGlassChanged: if (glass && Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !blurRule.running) blurRule.running = true
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded" && root.glass && !blurRule.running) blurRule.running = true;
        }
    }

    // `qs -p ~/Claude/iShell ipc call ishell screenshot` starts Serpantinum's screenshot overlay
    IpcHandler {
        target: "ishell"
        function screenshot(): void { Sys.screenshot(""); }
    }

    // monitors whose active workspace has a fullscreen window: their bar hides, the others keep theirs
    property var fsMonitors: []
    Process {
        id: fsProbe
        command: ["python3", "-I", "-c", "import json,subprocess as s\nj=lambda c:json.loads(s.check_output(['hyprctl','-j',c]))\nm={x['id']:x for x in j('monitors')}\nw={}\nfor c in j('clients'):\n  if c.get('mapped') and c.get('fullscreen',0)>0:\n    k=m.get(c['monitor'])\n    if k and k['activeWorkspace']['id']==c['workspace']['id']: w[k['name']]=1\nprint(json.dumps(list(w)))"]
        stdout: StdioCollector { onStreamFinished: { try { root.fsMonitors = JSON.parse(text); } catch (e) {} } }
    }
    Timer { id: fsDebounce; interval: 80; onTriggered: if (!fsProbe.running) fsProbe.running = true }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["fullscreen", "workspace", "workspacev2", "focusedmon", "focusedmonv2", "openwindow", "closewindow", "movewindow", "movewindowv2", "monitoradded", "monitorremoved", "activewindow"].indexOf(event.name) >= 0) fsDebounce.restart();
        }
    }

    // ---------------------------------------------------------------- bars
    Variants {
        model: Quickshell.screens

        Scope {
            id: scope
            required property var modelData

            // the menu open on this screen ("" = none) and where its bar button is
            property string openMenu: ""
            property real menuX: 0
            property real menuW: 0
            function show(name, item) { menuX = item.mapToItem(null, 0, 0).x; menuW = item.width; openMenu = name; }
            function toggle(name, item) { if (openMenu === name) openMenu = ""; else show(name, item); }
            // with a menu open, moving over another menu button switches to it, like macOS
            function hover(name, item) { if (openMenu !== "" && openMenu !== name) show(name, item); }

            PopupLayer {
                screen: scope.modelData
                menu: scope.openMenu
                anchorX: scope.menuX
                anchorW: scope.menuW
                barHeight: bar.implicitHeight
                appName: root.activeAppName()
                hasWindow: Hyprland.activeToplevel !== null
                onCloseRequested: scope.openMenu = ""
                onMenuRequested: name => { scope.openMenu = name; }
            }

        PanelWindow {
            id: bar
            screen: scope.modelData
            anchors { top: true; left: true; right: true }
            // the glass capsule floats: 4 px above and below it
            implicitHeight: Theme.menuBarHeight + (root.glass ? 8 : 0)
            color: "transparent"
            WlrLayershell.namespace: "ishell-menubar"
            WlrLayershell.layer: WlrLayer.Top
            visible: root.fsMonitors.indexOf(scope.modelData.name) < 0
            readonly property real pad: root.glass ? 16 : 8

            // ---- "opaque": the first version, a translucent dark strip with a hairline
            Rectangle {
                visible: root.style === "opaque"
                anchors.fill: parent
                color: Theme.glass
                Rectangle {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 1
                    color: Theme.hairline
                }
            }

            // ---- "glass": a floating Liquid Glass capsule. A fake: no screen capture and no shader,
            // just translucency, a top light and rim lights drawn with gradients, so it costs
            // nothing on the iGPU. (Hyprland blurs what is behind it, see hypr/ishell.lua.)
            Rectangle {
                id: capsule
                visible: root.glass
                x: 8; y: 4
                width: bar.width - 16; height: Theme.menuBarHeight
                radius: height / 2
                color: Qt.rgba(0.10, 0.10, 0.12, 0.30)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.26)

                // inner ring: the thickness of the glass edge
                Rectangle {
                    anchors.fill: parent; anchors.margins: 1
                    radius: parent.radius - 1
                    color: "transparent"
                    border.width: 1
                    border.color: Qt.rgba(1, 1, 1, 0.07)
                }
                // top light, fading out by the middle
                Rectangle {
                    anchors.fill: parent; anchors.margins: 1
                    radius: parent.radius - 1
                    gradient: Gradient {
                        GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.24) }
                        GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.03) }
                        GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0.09) }
                    }
                }
                // soft sheen sweeping across, like light catching a curved surface
                Rectangle {
                    anchors.fill: parent; anchors.margins: 1
                    radius: parent.radius - 1
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0.00; color: Qt.rgba(1, 1, 1, 0.07) }
                        GradientStop { position: 0.18; color: Qt.rgba(1, 1, 1, 0.00) }
                        GradientStop { position: 0.82; color: Qt.rgba(1, 1, 1, 0.00) }
                        GradientStop { position: 1.00; color: Qt.rgba(1, 1, 1, 0.07) }
                    }
                }
            }

            // ---- left: logo + active app
            Row {
                anchors { left: parent.left; leftMargin: bar.pad; verticalCenter: parent.verticalCenter }
                spacing: 2
                BarButton {
                    id: appleBtn
                    svg: "assets/sf/apple.logo.svg"; svgW: 14; svgH: 17
                    active: scope.openMenu === "apple"
                    onClicked: scope.toggle("apple", appleBtn)
                    onHoverEntered: scope.hover("apple", appleBtn)
                }
                BarButton {
                    id: appBtn
                    text: root.activeAppName(); bold: true
                    active: scope.openMenu === "app"
                    onClicked: scope.toggle("app", appBtn)
                    onHoverEntered: scope.hover("app", appBtn)
                }
                Repeater {
                    model: ["File", "Edit", "View", "Go", "Window", "Help"]
                    delegate: BarButton {
                        id: fb
                        required property string modelData
                        text: modelData
                        active: scope.openMenu === "f_" + modelData.toLowerCase()
                        onClicked: scope.toggle("f_" + modelData.toLowerCase(), fb)
                        onHoverEntered: scope.hover("f_" + modelData.toLowerCase(), fb)
                    }
                }
            }

            // ---- right: battery, Wi-Fi, Spotlight, Control Center, date/time, privacy dot
            Row {
                anchors { right: parent.right; rightMargin: bar.pad; verticalCenter: parent.verticalCenter }
                spacing: 0
                BarButton {
                    id: batteryBtn
                    active: scope.openMenu === "battery"
                    onClicked: scope.toggle("battery", batteryBtn)
                    onHoverEntered: scope.hover("battery", batteryBtn)
                    visible: root.hasBattery
                    svg: root.batterySvg(); svgW: 26; svgH: 13
                    glyphColor: root.batteryPct <= 15 && !root.charging ? Theme.red : Theme.barFg
                }
                BarButton {                                               // system tray: one dropdown with the apps' status icons
                    id: trayBtn
                    visible: SystemTray.items.values.length > 0 || root.minimizedCount > 0
                    svg: "assets/sf/ellipsis.svg"; svgW: 20; svgH: 20
                    active: scope.openMenu === "tray"
                    onClicked: scope.toggle("tray", trayBtn)
                    onHoverEntered: scope.hover("tray", trayBtn)
                }
                BarButton {
                    id: wifiBtn
                    svg: Networking.wifiEnabled ? "assets/sf/wifi.svg" : "assets/sf/wifi.slash.svg"; svgW: 18; svgH: 14
                    active: scope.openMenu === "wifi"
                    onClicked: scope.toggle("wifi", wifiBtn)
                    onHoverEntered: scope.hover("wifi", wifiBtn)
                }
                BarButton {                                               // Focus on: the moon, like macOS
                    id: focusBtn
                    visible: Settings.notifDnd
                    svg: "assets/sf/moon.fill.svg"; svgW: 14; svgH: 14
                    onClicked: scope.toggle("control", controlBtn)
                }
                BarButton {                                               // Bluetooth: opens its menu; dimmed while the adapter is off
                    id: btBtn
                    visible: Sys.btAdapter !== null && Sys.btAdapter !== undefined
                    opacity: Sys.btAdapter && Sys.btAdapter.enabled ? 1 : 0.45
                    svg: "assets/bluetooth.png"; svgW: 13; svgH: 17
                    active: scope.openMenu === "bluetooth"
                    onClicked: scope.toggle("bluetooth", btBtn)
                    onHoverEntered: scope.hover("bluetooth", btBtn)
                }
                BarButton { svg: "assets/sf/magnifyingglass.svg"; svgW: 15; svgH: 15; active: Sys.spotlightOpen; onClicked: Sys.toggleSpotlight() }   // Spotlight
                BarButton {
                    id: controlBtn
                    svg: "assets/sf/switch.2.svg"; svgW: 16; svgH: 16
                    active: scope.openMenu === "control"
                    onClicked: scope.toggle("control", controlBtn)
                    onHoverEntered: scope.hover("control", controlBtn)
                }

                BarButton {                                               // kit: date and time are two items (Date | Time)
                    id: clockBtn
                    text: I18n.es ? Qt.locale("es_ES").toString(clock.date, "ddd d MMM") : Qt.formatDateTime(clock.date, "ddd MMM d")
                    active: scope.openMenu === "clock"
                    onClicked: scope.toggle("clock", clockBtn)
                    onHoverEntered: scope.hover("clock", clockBtn)
                }
                BarButton {
                    id: timeBtn
                    text: I18n.es ? Qt.locale("es_ES").toString(clock.date, "H:mm") : Qt.formatDateTime(clock.date, "h:mm AP")
                    active: scope.openMenu === "clock"
                    onClicked: scope.toggle("clock", clockBtn)
                    onHoverEntered: scope.hover("clock", clockBtn)
                }
                Item {
                    visible: root.privacy !== ""
                    width: visible ? 16 : 0
                    height: Theme.menuBarHeight - 6
                    Rectangle {
                        anchors.centerIn: parent
                        width: 7; height: 7; radius: 3.5
                        color: root.privacy === "camera" ? Theme.green : Theme.orange
                    }
                }
            }
        }
        }
    }
}
