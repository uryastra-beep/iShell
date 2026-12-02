import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// General: storage, pending software updates (checkupdates, when installed) and shortcuts to Language & Region and About.
ColumnLayout {
    id: pane
    spacing: 12
    property real used: 0
    property real total: 1
    property string usedText: ""
    property int updates: -1

    Process {
        running: true
        command: ["sh", "-c", "df -B1 --output=used,size \"$HOME\" | tail -1"]
        stdout: StdioCollector { onStreamFinished: { const f = this.text.trim().split(/\s+/); pane.used = parseFloat(f[0]); pane.total = parseFloat(f[1]) || 1;
            pane.usedText = (pane.used / 1e9).toFixed(0) + " GB of " + (pane.total / 1e9).toFixed(0) + " GB used"; } }
    }
    Process {
        running: true
        command: ["sh", "-c", "command -v checkupdates >/dev/null && checkupdates 2>/dev/null | wc -l || echo -1"]
        stdout: StdioCollector { onStreamFinished: pane.updates = parseInt(this.text.trim()) }
    }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Storage"); subtitle: pane.usedText
            Rectangle { width: 160; height: 8; radius: 4; color: Pal.dark ? "#4a4846" : "#d6d2ca"
                Rectangle { width: parent.width * Math.min(1, pane.used / pane.total); height: 8; radius: 4; color: Pal.accent } }
        }
        SettingRow {
            title: I18n.tr("Software Update")
            subtitle: pane.updates < 0 ? I18n.tr("Install pacman-contrib to check for updates.") : ""
            separator: false
            Text { text: pane.updates < 0 ? "—" : pane.updates === 0 ? I18n.tr("Up to date") : pane.updates + " " + I18n.tr("updates")
                   color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
        }
    }
    Card {
        Layout.fillWidth: true
        SettingRow { title: I18n.tr("About"); subtitle: I18n.tr("Name, system and hardware"); clickable: true; onActivated: Sys.openSettings("about")
            Text { text: "›"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 18 } }
        SettingRow { title: I18n.tr("Language & Region"); clickable: true; separator: false; onActivated: Sys.openSettings("language")
            Text { text: "›"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 18 } }
    }
}
