import QtQuick
import Quickshell
import Quickshell.Bluetooth
import "../"

// Auto-connect (Settings > Bluetooth): for each device switched on there, whenever it is paired but not connected this does what the
// Connect button does, again and again: after 6 s, then 10, 15 and every 30 s from then on, until it is back. For headphones that keep dropping.
// It stays out of the way while the adapter is off, while a connection is already in progress, and for 10 minutes after
// you disconnected that device yourself from iShell (Sys.btDisconnect).
Scope {
    id: mgr
    property var nextTry: ({})     // address -> ms timestamp of the next attempt
    property var attempts: ({})    // address -> attempts since it dropped
    readonly property var steps: [6000, 10000, 15000, 30000]

    function tick() {
        const ad = Bluetooth.defaultAdapter;
        if (!ad || !ad.enabled) return;
        const now = Date.now();
        for (const d of Bluetooth.devices.values) {
            if (!d.paired || !Settings.btAutoConnectOn(d.address)) continue;
            if (d.connected) { delete attempts[d.address]; delete nextTry[d.address]; continue; }
            if (d.state === BluetoothDeviceState.Connecting || d.state === BluetoothDeviceState.Disconnecting) continue;
            if ((Settings.btPaused[d.address] || 0) > now) continue;
            const n = attempts[d.address] || 0;
            if (nextTry[d.address] === undefined) { nextTry[d.address] = now + steps[0]; continue; }   // just dropped: wait a moment first
            if (now < nextTry[d.address]) continue;
            d.connect();
            attempts[d.address] = n + 1;
            nextTry[d.address] = now + steps[Math.min(n + 1, steps.length - 1)];
        }
    }
    Timer { interval: 2000; running: Settings.btAutoConnect.length > 0; repeat: true; onTriggered: mgr.tick() }
}
