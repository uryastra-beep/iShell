import QtQuick
import Quickshell.Bluetooth
import "../../"
import "../../components"

// Bluetooth menu, like the Wi-Fi one: the adapter switch and your paired devices (a check marks the connected ones).
// Pairing new devices goes through Settings.
GlassPanel {
    id: m
    width: 280
    signal done()

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var paired: Bluetooth.devices.values.filter(d => d.paired).slice().sort((a, b) => {
        if (a.connected !== b.connected) return a.connected ? -1 : 1;
        return (a.name || a.deviceName || "").localeCompare(b.name || b.deviceName || "");
    })
    function stateText(d) {
        if (d.state === BluetoothDeviceState.Connecting) return I18n.tr("Connecting…");
        if (d.state === BluetoothDeviceState.Disconnecting) return I18n.tr("Disconnecting…");
        return "";
    }

    Column {
        width: parent.width
        Item {
            width: parent.width; height: 30
            Text {
                x: 10; anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Bluetooth"); color: Theme.fg
                font.family: Theme.fontFamily; font.pixelSize: Theme.textSize; font.weight: Font.DemiBold
            }
            GlassSwitch {
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                checked: m.adapter ? m.adapter.enabled : false
                enabled: m.adapter !== null
                onToggled: v => { if (m.adapter) m.adapter.enabled = v; }
            }
        }
        MenuRow { separator: true; visible: m.adapter !== null && m.adapter.enabled && m.paired.length > 0; height: visible ? implicitHeight : 0 }
        Repeater {
            model: m.adapter && m.adapter.enabled ? m.paired.slice(0, 8) : []
            delegate: MenuRow {
                required property var modelData
                text: modelData.name || modelData.deviceName || modelData.address
                glyph: modelData.connected ? "\u{f012c}" : ""
                hint: m.stateText(modelData)
                onTriggered: { modelData.connected ? Sys.btDisconnect(modelData) : Sys.btConnect(modelData); m.done(); }
            }
        }
        MenuRow { text: I18n.tr("No paired devices"); enabled: false
                  visible: m.adapter !== null && m.adapter.enabled && m.paired.length === 0; height: visible ? implicitHeight : 0 }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Bluetooth Settings…"); onTriggered: { Sys.openSettings("bluetooth"); m.done(); } }
    }
}
