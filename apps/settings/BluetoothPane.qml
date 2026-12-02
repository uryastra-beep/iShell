import QtQuick
import QtQuick.Layouts
import Quickshell.Bluetooth
import "../../"

// Bluetooth: adapter switch, paired devices (connect / disconnect / forget), scan and pair nearby ones.
ColumnLayout {
    id: pane
    spacing: 12

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property var paired: Bluetooth.devices.values.filter(d => d.paired)
    readonly property var nearby: adapter && adapter.discovering ? Bluetooth.devices.values.filter(d => !d.paired) : []
    function stateText(d) {
        if (d.pairing) return I18n.tr("Pairing…");
        if (d.state === BluetoothDeviceState.Connecting) return I18n.tr("Connecting…");
        if (d.state === BluetoothDeviceState.Disconnecting) return I18n.tr("Disconnecting…");
        if (d.connected) return I18n.tr("Connected") + (d.batteryAvailable ? " · " + Math.round(d.battery * 100) + "%" : "");
        return I18n.tr("Not connected");
    }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Bluetooth")
            subtitle: pane.adapter ? I18n.tr("Now discoverable as “") + pane.adapter.name + "”" : I18n.tr("No Bluetooth adapter found")
            separator: pane.adapter !== null
            Toggle { visible: pane.adapter !== null; checked: pane.adapter ? pane.adapter.enabled : false
                     onToggled: v => { if (pane.adapter) pane.adapter.enabled = v; } }
        }
        SettingRow {
            visible: pane.adapter !== null && pane.adapter.enabled
            title: I18n.tr("Scan for new devices")
            subtitle: I18n.tr("Turn on to see nearby devices you can pair with.")
            separator: false
            Toggle { checked: pane.adapter ? pane.adapter.discovering : false
                     onToggled: v => { if (pane.adapter) pane.adapter.discovering = v; } }
        }
    }

    Text { visible: pane.adapter && pane.adapter.enabled; text: I18n.tr("My Devices"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        visible: pane.adapter && pane.adapter.enabled && pane.paired.length > 0
        Repeater {
            model: pane.paired
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: modelData.name || modelData.deviceName || modelData.address
                subtitle: pane.stateText(modelData)
                separator: index < pane.paired.length - 1
                Row {
                    spacing: 8
                    Row {
                        spacing: 6; anchors.verticalCenter: parent.verticalCenter
                        Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Auto-connect"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
                        Toggle { anchors.verticalCenter: parent.verticalCenter
                                 checked: Settings.btAutoConnectOn(modelData.address)
                                 onToggled: v => Settings.btSetAutoConnect(modelData.address, v) }
                    }
                    PushButton { text: modelData.connected ? I18n.tr("Disconnect") : I18n.tr("Connect")
                                 onClicked: modelData.connected ? Sys.btDisconnect(modelData) : Sys.btConnect(modelData) }
                    PushButton { text: I18n.tr("Forget"); danger: true; onClicked: modelData.forget() }
                }
            }
        }
    }
    Text { visible: pane.adapter && pane.adapter.enabled && pane.paired.length === 0
           text: I18n.tr("No paired devices yet. Turn on scanning above to find some.")
           color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }

    Text { visible: pane.nearby.length > 0; text: I18n.tr("Nearby Devices"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        visible: pane.nearby.length > 0
        Repeater {
            model: pane.nearby
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: modelData.name || modelData.deviceName || modelData.address
                separator: index < pane.nearby.length - 1
                PushButton { text: modelData.pairing ? I18n.tr("Pairing…") : I18n.tr("Connect"); prominent: true; onClicked: modelData.pair() }
            }
        }
    }
}
