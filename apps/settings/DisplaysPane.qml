import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// Displays: every monitor Hyprland drives (read from `hyprctl monitors`), the built-in screen's brightness and Night Shift.
ColumnLayout {
    id: pane
    spacing: 12
    property var monitors: []
    property real brightness: -1
    property bool night: false
    readonly property string blScript: Quickshell.env("HOME") + "/.local/share/serpantinum/src/scripts/blue_light_filter.sh"

    Process {
        running: true; command: ["hyprctl", "monitors", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { pane.monitors = JSON.parse(this.text); } catch (e) {} } }
    }
    Process {
        running: true; command: ["brightnessctl", "-m"]
        stdout: StdioCollector { onStreamFinished: { const f = this.text.trim().split(","); const p = f.length >= 4 ? parseInt(f[3]) : NaN; if (!isNaN(p)) pane.brightness = p / 100; } }
    }
    Process { id: nightGet; running: true; command: ["bash", pane.blScript, "status"]
        stdout: StdioCollector { onStreamFinished: pane.night = this.text.trim().toLowerCase().indexOf("on") >= 0 } }
    Process { id: nightSet; onExited: nightGet.running = true }
    property real pending: -1
    Timer { id: bri; interval: 70; onTriggered: if (pane.pending >= 0) Sys.run(["brightnessctl", "-n2", "set", Math.round(pane.pending * 100) + "%"]) }

    Repeater {
        model: pane.monitors
        delegate: Card {
            required property var modelData
            Layout.fillWidth: true
            SettingRow {
                title: modelData.description || modelData.name
                subtitle: modelData.name
                Text { text: modelData.width + " × " + modelData.height + " @ " + Math.round(modelData.refreshRate) + " Hz"
                       color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
            }
            SettingRow {
                title: I18n.tr("Scale")
                Text { text: modelData.scale + "×"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
            }
            SettingRow {
                title: I18n.tr("Position")
                separator: false
                Text { text: modelData.x + ", " + modelData.y + (modelData.focused ? "  • " + I18n.tr("Main display") : "")
                       color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
            }
        }
    }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Brightness")
            visible: pane.brightness >= 0
            Slider { value: Math.max(0, pane.brightness); onMoved: v => { pane.brightness = v; pane.pending = v; bri.restart(); } }
        }
        SettingRow {
            title: I18n.tr("Night Shift")
            subtitle: I18n.tr("Warms the colours of the screen.")
            separator: false
            Toggle { checked: pane.night; onToggled: v => { pane.night = v; nightSet.command = ["bash", pane.blScript, "toggle"]; nightSet.running = true; } }
        }
    }
    Text {
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: I18n.tr("Resolution, refresh rate and layout are set in your Hyprland monitor configuration.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 11
    }
}
