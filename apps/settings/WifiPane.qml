import QtQuick
import QtQuick.Layouts
import Quickshell.Networking
import "../../"

// Wi-Fi: radio switch, nearby networks (from NetworkManager), connect / disconnect / forget, join with a password.
ColumnLayout {
    id: pane
    spacing: 12

    readonly property var wifi: {
        for (const d of Networking.devices.values) if (d.type === DeviceType.Wifi) return d;
        return null;
    }
    readonly property var wired: Networking.devices.values.filter(d => d.type === DeviceType.Wired)
    readonly property var networks: {
        if (!wifi) return [];
        return wifi.networks.values.filter(n => n.name !== "").slice().sort((a, b) => {
            if (a.connected !== b.connected) return a.connected ? -1 : 1;
            if (a.known !== b.known) return a.known ? -1 : 1;
            return b.signalStrength - a.signalStrength;
        });
    }
    readonly property var current: networks.length && networks[0].connected ? networks[0] : null
    function signalGlyph(s) { return s > 0.75 ? "\u{f0928}" : s > 0.5 ? "\u{f0925}" : s > 0.25 ? "\u{f0922}" : "\u{f091f}"; }

    // only scan while this pane is open
    Component.onCompleted: if (wifi) wifi.scannerEnabled = true
    Component.onDestruction: if (wifi) wifi.scannerEnabled = false
    onWifiChanged: if (wifi) wifi.scannerEnabled = true

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Wi-Fi")
            subtitle: !Networking.wifiEnabled ? I18n.tr("Wi-Fi is turned off") : pane.current ? I18n.tr("Connected to ") + pane.current.name : I18n.tr("Not connected")
            separator: pane.wired.length > 0
            Toggle { checked: Networking.wifiEnabled; onToggled: v => Networking.wifiEnabled = v }
        }
        Repeater {
            model: pane.wired
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: I18n.tr("Ethernet")
                subtitle: modelData.name
                separator: false
                Text { text: modelData.hasLink ? I18n.tr("Connected") : I18n.tr("No cable"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
            }
        }
    }

    Text { visible: Networking.wifiEnabled && pane.networks.length > 0; text: I18n.tr("Networks"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        visible: Networking.wifiEnabled && pane.networks.length > 0
        Repeater {
            model: pane.networks
            delegate: SettingRow {
                id: row
                required property var modelData
                required property int index
                property bool asking: false
                readonly property bool secured: modelData.security !== WifiSecurityType.Open && modelData.security !== WifiSecurityType.Owe
                title: modelData.name
                subtitle: modelData.connected ? I18n.tr("Connected") : modelData.known ? I18n.tr("Known network") : secured ? I18n.tr("Secured") : I18n.tr("Open")
                separator: index < pane.networks.length - 1
                Row {
                    spacing: 8
                    Text { anchors.verticalCenter: parent.verticalCenter; visible: !row.asking
                           text: pane.signalGlyph(modelData.signalStrength); color: Pal.dim; font.family: Theme.iconFont; font.pixelSize: 16 }
                    // normal buttons
                    Row {
                        visible: !row.asking; spacing: 8
                        PushButton { visible: modelData.known; text: I18n.tr("Forget"); danger: true; onClicked: modelData.forget() }
                        PushButton {
                            text: modelData.connected ? I18n.tr("Disconnect") : I18n.tr("Connect")
                            prominent: !modelData.connected
                            onClicked: {
                                if (modelData.connected) modelData.disconnect();
                                else if (modelData.known || !row.secured) modelData.connect();
                                else row.asking = true;
                            }
                        }
                    }
                    // password entry for a new secured network
                    Row {
                        visible: row.asking; spacing: 8
                        Rectangle {
                            width: 150; height: 24; radius: 6; color: Pal.field
                            TextInput {
                                id: psk
                                anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                                verticalAlignment: TextInput.AlignVCenter
                                echoMode: TextInput.Password
                                color: Pal.text; font.family: Pal.font; font.pixelSize: 13
                                onAccepted: { modelData.connectWithPsk(text); row.asking = false; text = ""; }
                                Text { visible: !psk.text; text: I18n.tr("Password"); color: Pal.dim; font: psk.font; anchors.verticalCenter: parent.verticalCenter }
                            }
                        }
                        PushButton { text: I18n.tr("Join"); prominent: true; onClicked: { modelData.connectWithPsk(psk.text); row.asking = false; psk.text = ""; } }
                        PushButton { text: I18n.tr("Cancel"); onClicked: { row.asking = false; psk.text = ""; } }
                    }
                }
            }
        }
    }
}
