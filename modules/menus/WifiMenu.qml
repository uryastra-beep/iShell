import QtQuick
import Quickshell.Networking
import "../../"
import "../../components"

// Wi-Fi menu: radio switch and nearby networks. Joining a new secured network goes through Settings.
GlassPanel {
    id: m
    width: 280
    signal done()

    // scan only while the menu is open
    Component.onCompleted: if (Sys.wifi) Sys.wifi.scannerEnabled = true
    Component.onDestruction: if (Sys.wifi) Sys.wifi.scannerEnabled = false

    Column {
        width: parent.width
        Item {
            width: parent.width; height: 30
            Text {
                x: 10; anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Wi-Fi"); color: Theme.fg
                font.family: Theme.fontFamily; font.pixelSize: Theme.textSize; font.weight: Font.DemiBold
            }
            GlassSwitch {
                anchors { right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                checked: Networking.wifiEnabled
                onToggled: v => Networking.wifiEnabled = v
            }
        }
        MenuRow { separator: true; visible: Networking.wifiEnabled && Sys.networks.length > 0; height: visible ? implicitHeight : 0 }
        Repeater {
            model: Networking.wifiEnabled ? Sys.networks.slice(0, 8) : []
            delegate: MenuRow {
                required property var modelData
                readonly property bool secured: modelData.security !== WifiSecurityType.Open && modelData.security !== WifiSecurityType.Owe
                text: modelData.name
                glyph: modelData.connected ? "\u{f012c}" : ""
                hint: Sys.signalGlyph(modelData.signalStrength) + (secured ? " \u{f033e}" : "")
                onTriggered: {
                    if (modelData.connected) modelData.disconnect();
                    else if (modelData.known || !secured) modelData.connect();
                    else Sys.openSettings("wifi");
                    m.done();
                }
            }
        }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Wi-Fi Settings…"); onTriggered: { Sys.openSettings("wifi"); m.done(); } }
    }
}
