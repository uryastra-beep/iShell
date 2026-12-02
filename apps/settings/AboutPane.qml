import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// About: real facts read from the system.
ColumnLayout {
    id: pane
    spacing: 12
    property var facts: []

    Process {
        running: true
        command: ["sh", Quickshell.shellPath("apps/settings/about.sh")]
        stdout: SplitParser {
            onRead: line => {
                const i = line.indexOf("|");
                if (i > 0) pane.facts = pane.facts.concat([{ k: line.substring(0, i), v: line.substring(i + 1) }]);
            }
        }
    }

    Card {
        Layout.fillWidth: true
        Repeater {
            model: pane.facts
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: I18n.tr(modelData.k)
                separator: index < pane.facts.length - 1
                Text {
                    text: modelData.k === "Uptime" ? I18n.duration(modelData.v) : modelData.v; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13
                    width: Math.min(implicitWidth, 420); elide: Text.ElideRight
                }
            }
        }
    }
}
