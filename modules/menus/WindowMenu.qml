import QtQuick
import Quickshell
import "../../"
import "../../components"

// Menu of the active app's name: Hyprland window actions on the focused window.
// (Wayland has no global app menu, so File/Edit/View of the app cannot be shown.)
GlassPanel {
    id: m
    width: 250
    property string appName: ""
    property bool hasWindow: true
    signal done()

    function act(lua) { Sys.hypr(lua); m.done(); }
    // Move & Resize (macOS Window menu): tile the focused window on part of its screen (scripts/ishell-tile)
    property bool tileOpen: false
    function tile(place) { Sys.run([Quickshell.shellPath("scripts/ishell-tile"), place]); m.done(); }

    Column {
        width: parent.width
        MenuRow { text: m.appName; enabled: false }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Close Window"); enabled: m.hasWindow; onTriggered: m.act("hl.dsp.window.close()") }
        MenuRow { text: I18n.tr("Enter Full Screen"); enabled: m.hasWindow; onTriggered: m.act("hl.dsp.window.fullscreen()") }
        MenuRow { text: I18n.tr("Float / Tile"); enabled: m.hasWindow; onTriggered: m.act("hl.dsp.window.float({ action = \"toggle\" })") }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Move & Resize"); hint: "\u203a"; enabled: m.hasWindow
                  onTriggered: m.tileOpen = !m.tileOpen; onHoveredChanged: if (hovered && m.hasWindow) m.tileOpen = true }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Move to Previous Workspace"); enabled: m.hasWindow; onTriggered: m.act("hl.dsp.window.move({ workspace = \"e-1\" })") }
        MenuRow { text: I18n.tr("Move to Next Workspace"); enabled: m.hasWindow; onTriggered: m.act("hl.dsp.window.move({ workspace = \"e+1\" })") }
    }

    Loader {
        parent: m
        active: m.tileOpen
        x: m.width + 2
        y: 5 + 24 + 11 + 24 * 3 + 11 - 5
        sourceComponent: GlassPanel {
            width: 210
            pad: 5
            backdrop: m.backdrop
            origin: Qt.vector2d(m.origin.x + m.width + 2, m.origin.y)
            screenSize: m.screenSize
            Column {
                width: parent.width
                MenuRow { text: I18n.tr("Left"); hint: "\u2303\u2325\u2190"; onTriggered: m.tile("left") }
                MenuRow { text: I18n.tr("Right"); hint: "\u2303\u2325\u2192"; onTriggered: m.tile("right") }
                MenuRow { text: I18n.tr("Top"); hint: "\u2303\u2325\u2191"; onTriggered: m.tile("top") }
                MenuRow { text: I18n.tr("Bottom"); hint: "\u2303\u2325\u2193"; onTriggered: m.tile("bottom") }
                MenuRow { separator: true }
                MenuRow { text: I18n.tr("Top Left"); onTriggered: m.tile("top-left") }
                MenuRow { text: I18n.tr("Top Right"); onTriggered: m.tile("top-right") }
                MenuRow { text: I18n.tr("Bottom Left"); onTriggered: m.tile("bottom-left") }
                MenuRow { text: I18n.tr("Bottom Right"); onTriggered: m.tile("bottom-right") }
                MenuRow { separator: true }
                MenuRow { text: I18n.tr("Fill"); hint: "\u2303\u2325F"; onTriggered: m.tile("fill") }
                MenuRow { text: I18n.tr("Center"); hint: "\u2303\u2325C"; onTriggered: m.tile("center") }
            }
        }
    }
}
