import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// Network: the active connections (nmcli), the address of each and the system DNS. Wi-Fi itself lives in its own pane.
ColumnLayout {
    id: pane
    spacing: 12
    property var conns: []

    Process {
        running: true
        command: ["sh", "-c", "nmcli -t -f NAME,TYPE,DEVICE connection show --active | grep -v ':loopback:' | while IFS=: read -r n t d; do ip=$(ip -4 -o addr show dev \"$d\" 2>/dev/null | awk '{print $4}' | head -1); printf '%s|%s|%s|%s\\n' \"$n\" \"$t\" \"$d\" \"$ip\"; done"]
        stdout: StdioCollector {
            onStreamFinished: pane.conns = this.text.split("\n").filter(l => l !== "").map(l => { const f = l.split("|"); return { name: f[0], type: f[1], dev: f[2], ip: f[3] }; })
        }
    }
    property string dns: ""
    Process { running: true; command: ["sh", "-c", "resolvectl dns 2>/dev/null | head -3 | sed 's/^[^:]*: *//' | tr '\\n' ' '"]
        stdout: StdioCollector { onStreamFinished: pane.dns = this.text.trim() } }

    function kind(t) { return t.indexOf("wireless") >= 0 ? "Wi-Fi" : t === "ethernet" ? "Ethernet" : t === "wireguard" ? "VPN (WireGuard)" : t === "tun" ? "VPN" : t; }

    Card {
        Layout.fillWidth: true
        Repeater {
            model: pane.conns
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: modelData.name; subtitle: pane.kind(modelData.type) + " · " + modelData.dev
                separator: index < pane.conns.length - 1
                Row {
                    spacing: 8
                    Rectangle { anchors.verticalCenter: parent.verticalCenter; width: 8; height: 8; radius: 4; color: Theme.green }
                    Text { text: modelData.ip || I18n.tr("Connected"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
                }
            }
        }
        SettingRow { visible: pane.conns.length === 0; title: I18n.tr("Not connected"); separator: false }
    }
    Card {
        Layout.fillWidth: true
        SettingRow { title: "DNS"; visible: pane.dns !== ""
            Text { text: pane.dns; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13; width: Math.min(implicitWidth, 360); elide: Text.ElideRight } }
        SettingRow { title: I18n.tr("Wi-Fi"); subtitle: I18n.tr("Networks and passwords"); clickable: true; separator: false; onActivated: Sys.openSettings("wifi")
            Text { text: "›"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 18 } }
    }
}
