pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Networking
import Quickshell.Bluetooth

// What the bar's menus act on: the Wi-Fi device, the Bluetooth adapter and the commands they run.
QtObject {
    readonly property var wifi: {
        for (const d of Networking.devices.values) if (d.type === DeviceType.Wifi) return d;
        return null;
    }
    readonly property var networks: {
        if (!wifi) return [];
        return wifi.networks.values.filter(n => n.name !== "").slice().sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return b.signalStrength - a.signalStrength;
        });
    }
    readonly property var currentNetwork: networks.length && networks[0].connected ? networks[0] : null
    readonly property var btAdapter: Bluetooth.defaultAdapter
    readonly property var btConnected: Bluetooth.devices.values.filter(d => d.connected)

    // a device the user disconnected by hand: Auto-connect leaves it alone for 10 minutes (kept in settings.json so the Settings app and the shell agree)
    function btDisconnect(d) { Settings.set("bluetooth.paused", Object.assign({}, Settings.btPaused, { [d.address]: Date.now() + 600000 })); d.disconnect(); }
    function btConnect(d) { const p = Object.assign({}, Settings.btPaused); delete p[d.address]; Settings.set("bluetooth.paused", p); d.connect(); }
    function signalGlyph(s) { return s > 0.75 ? "\u{f0928}" : s > 0.5 ? "\u{f0925}" : s > 0.25 ? "\u{f0922}" : "\u{f091f}"; }

    // Edit Widgets mode for the desktop widgets (modules/DeskWidgets.qml)
    property bool widgetsEditing: false
    function run(args) { Quickshell.execDetached(args); }
    // Spotlight (modules/Spotlight.qml): opened by Super, the menu bar's magnifier and `qs ipc call spotlight toggle`
    property bool spotlightOpen: false
    function toggleSpotlight() { spotlightOpen = !spotlightOpen; }
    // Launchpad (F4) and Mission Control (F3): full-screen overlays (modules/Launchpad.qml, modules/MissionControl.qml)
    property bool launchpadOpen: false
    property bool missionOpen: false
    // Force Quit Applications (modules/ForceQuit.qml)
    property bool forceQuitOpen: false
    function toggleLaunchpad() { missionOpen = false; spotlightOpen = false; launchpadOpen = !launchpadOpen; }
    function toggleMission() { launchpadOpen = false; spotlightOpen = false; missionOpen = !missionOpen; }
    // a Hyprland Lua dispatcher, e.g. hypr("hl.dsp.window.close()")
    function hypr(lua) { run(["hyprctl", "dispatch", lua]); }
    // Serpantinum's screenshot overlay (see scripts/srp-shot.sh); args: "--edit" or "--full"
    // (the short sleep lets a closing menu leave the screen before it is frozen)
    function screenshot(arg) { run(["sh", "-c", "sleep 0.3; exec bash \"$@\"", "sh", Quickshell.shellPath("scripts/srp-shot.sh")].concat(arg ? [arg] : [])); }
    // the System Settings app, optionally on a pane (wifi, bluetooth, sound, battery, about, ...)
    function openSettings(pane) {
        run(["sh", "-c", "ISHELL_PANE=\"$1\" exec qs -p \"$2\" --no-duplicate", "sh", pane || "", Quickshell.shellPath("settings.qml")]);
    }
}
