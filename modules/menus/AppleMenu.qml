import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../components"

// The Apple menu: About, Settings, Recent Items, Force Quit, power actions.
GlassPanel {
    id: m
    width: 240
    signal done()

    // Recent Items: the last files the desktop opened (~/.local/share/recently-used.xbel), newest first
    property var recent: []
    property bool recentOpen: false
    Process {
        id: recentProc
        running: true
        command: ["sh", "-c", "f=\"$HOME/.local/share/recently-used.xbel\"; [ -r \"$f\" ] && grep -o 'href=\"file://[^\"]*\"' \"$f\" | sed 's/^href=\"file:\\/\\///; s/\"$//' | tac | head -10 | while IFS= read -r p; do printf '%b\\n' \"$(printf '%s' \"$p\" | sed 's/%/\\\\x/g')\"; done"]
        stdout: StdioCollector { onStreamFinished: m.recent = text.split("\n").filter(l => l !== "" && l.charAt(0) === "/") }
    }

    Column {
        width: parent.width
        MenuRow { text: I18n.tr("About This PC"); onTriggered: { Sys.openSettings("about"); m.done(); } }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("System Settings…"); onTriggered: { Sys.openSettings(""); m.done(); } }
        MenuRow { separator: true }
        MenuRow {
            id: recentRow
            text: I18n.tr("Recent Items"); hint: "›"
            onTriggered: m.recentOpen = !m.recentOpen
            onHoveredChanged: if (hovered) m.recentOpen = true
        }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Force Quit…"); hint: "⌥⌘⎋"; onTriggered: { Sys.forceQuitOpen = true; m.done(); } }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Lock Screen"); hint: "⌃⌘Q"; onTriggered: { Sys.run(["loginctl", "lock-session"]); m.done(); } }
        MenuRow { text: I18n.tr("Sleep"); onTriggered: { Sys.run(["systemctl", "suspend"]); m.done(); } }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Restart…"); confirm: true; onTriggered: { Sys.run(["systemctl", "reboot"]); m.done(); } }
        MenuRow { text: I18n.tr("Shut Down…"); confirm: true; onTriggered: { Sys.run(["systemctl", "poweroff"]); m.done(); } }
        MenuRow { separator: true }
        MenuRow {
            text: I18n.tr("Log Out…"); hint: "⇧⌘Q"; confirm: true
            onTriggered: {
                Sys.run(["sh", "-c", "command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch 'hl.dsp.exit()'"]);
                m.done();
            }
        }
    }

    // the submenu hangs off the right edge, level with its row
    Loader {
        parent: m
        active: m.recentOpen
        x: m.width + 2
        y: 5 + 24 + 11 + 24 + 11 - 5
        sourceComponent: GlassPanel {
            width: 260
            pad: 5
            backdrop: m.backdrop
            origin: Qt.vector2d(m.origin.x + m.width + 2, m.origin.y)
            screenSize: m.screenSize
            Column {
                width: parent.width
                Repeater {
                    model: m.recent
                    delegate: MenuRow {
                        required property string modelData
                        text: modelData.substring(modelData.lastIndexOf("/") + 1)
                        onTriggered: { Sys.run(["xdg-open", modelData]); m.done(); }
                    }
                }
                MenuRow { visible: m.recent.length === 0; text: I18n.tr("No recent items"); enabled: false }
            }
        }
    }
}
