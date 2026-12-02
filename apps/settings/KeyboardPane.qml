import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// Keyboard: the layout and repeat settings Hyprland reports, and iShell's own shortcuts.
ColumnLayout {
    id: pane
    spacing: 12
    property string layouts: ""
    property string active: ""
    property int rate: 0
    property int delay: 0

    Process { running: true; command: ["hyprctl", "getoption", "input:kb_layout", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { pane.layouts = JSON.parse(this.text).str; } catch (e) {} } } }
    Process { running: true; command: ["hyprctl", "getoption", "input:repeat_rate", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { pane.rate = JSON.parse(this.text).int; } catch (e) {} } } }
    Process { running: true; command: ["hyprctl", "getoption", "input:repeat_delay", "-j"]
        stdout: StdioCollector { onStreamFinished: { try { pane.delay = JSON.parse(this.text).int; } catch (e) {} } } }
    Process { running: true; command: ["sh", "-c", "hyprctl devices -j | python3 -c \"import sys,json;d=json.load(sys.stdin);k=[x for x in d['keyboards'] if x.get('main')] or d['keyboards'];print(k[0].get('active_keymap','') if k else '')\""]
        stdout: StdioCollector { onStreamFinished: pane.active = this.text.trim() } }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Input source")
            subtitle: pane.layouts !== "" ? I18n.tr("Layouts configured in Hyprland: ") + pane.layouts : ""
            Text { text: pane.active || "—"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
        }
        SettingRow {
            title: I18n.tr("Key repeat rate")
            Text { text: pane.rate > 0 ? pane.rate + " / s" : "—"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
        }
        SettingRow {
            title: I18n.tr("Delay until repeat")
            separator: false
            Text { text: pane.delay > 0 ? pane.delay + " ms" : "—"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
        }
    }

    Text { text: I18n.tr("Keyboard Shortcuts"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Text {
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: I18n.tr("Shown for a normal PC keyboard. The Mac symbol is in grey, in case you see it somewhere else.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 11
    }
    Card {
        Layout.fillWidth: true
        Repeater {
            model: [
                { k: "Spotlight (search)", pc: "Windows + Space", mac: "\u2318 Space" },
                { k: "Mission Control (all windows)", pc: "F3", mac: "F3" },
                { k: "Launchpad (all apps)", pc: "F4", mac: "F4" },
                { k: "Finder", pc: "Windows + E", mac: "\u2318 E" },
                { k: "Lock Screen", pc: "Windows + Shift + L", mac: "\u21e7 \u2318 L" },
                { k: "Force Quit", pc: "Windows + Alt + Esc", mac: "\u2325 \u2318 \u238b" },
                { k: "Window to the left half", pc: "Ctrl + Alt + \u2190", mac: "\u2303 \u2325 \u2190" },
                { k: "Window to the right half", pc: "Ctrl + Alt + \u2192", mac: "\u2303 \u2325 \u2192" },
                { k: "Window fills the screen", pc: "Ctrl + Alt + F", mac: "\u2303 \u2325 F" },
                { k: "Window in the centre", pc: "Ctrl + Alt + C", mac: "\u2303 \u2325 C" }
            ]
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: I18n.tr(modelData.k); separator: index < 9
                Row {
                    spacing: 10
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.pc; color: Pal.text; font.family: Pal.font; font.pixelSize: 13 }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.mac; color: Pal.dim; font.family: Pal.font; font.pixelSize: 11; opacity: 0.7 }
                }
            }
        }
    }

    // a small key translator: Mac symbols -> the key on a PC keyboard (opens and closes)
    property bool legendOpen: false
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("What do these symbols mean?")
            subtitle: I18n.tr("Mac keys and the key they are on your keyboard")
            clickable: true; separator: pane.legendOpen
            onActivated: pane.legendOpen = !pane.legendOpen
            Text { text: pane.legendOpen ? "\u2304" : "\u203a"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 18 }
        }
        Repeater {
            model: pane.legendOpen ? [
                { s: "\u2318", n: "Command", pc: "Windows key (Super)" },
                { s: "\u2325", n: "Option", pc: "Alt" },
                { s: "\u2303", n: "Control", pc: "Ctrl" },
                { s: "\u21e7", n: "Shift", pc: "Shift (the up arrow)" },
                { s: "\u238b", n: "Escape", pc: "Esc" },
                { s: "\u23ce", n: "Return", pc: "Enter" },
                { s: "\u232b", n: "Delete", pc: "Backspace" },
                { s: "\u2326", n: "Forward Delete", pc: "Delete" },
                { s: "\u21e5", n: "Tab", pc: "Tab" },
                { s: "\u21ea", n: "Caps Lock", pc: "Caps Lock" },
                { s: "\u2190 \u2191 \u2192 \u2193", n: "Arrows", pc: "Arrow keys" },
                { s: "F3 / F4", n: "Mission Control / Launchpad", pc: "F3 / F4 (on a laptop you may need Fn)" }
            ] : []
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: modelData.n; separator: index < 11
                Row {
                    spacing: 12
                    Text { anchors.verticalCenter: parent.verticalCenter; text: modelData.pc; color: Pal.text; font.family: Pal.font; font.pixelSize: 13 }
                    Text { anchors.verticalCenter: parent.verticalCenter; width: 70; horizontalAlignment: Text.AlignRight; text: modelData.s
                           color: Pal.accent; font.family: Pal.font; font.pixelSize: 16 }
                }
            }
        }
    }
    Text {
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: I18n.tr("On a Mac, \u2318 is the key that does most things (copy is \u2318 C). On your PC the Windows key plays that part for iShell. Layout and repeat are set in your Hyprland configuration.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 11
    }
}
