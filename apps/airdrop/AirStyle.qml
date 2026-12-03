pragma Singleton
import QtQuick
import "../../"

// Airdrop = macOS Finder > AirDrop, dark. Every value is the one measured from the reference screenshots
// (Finder > AirDrop window measurements). 1 px = 1 pt here.
QtObject {
    readonly property string font: Theme.fontFamily
    readonly property color bg: "#1e1e1e"          // content
    readonly property color bar: "#363636"         // toolbar + status bar
    readonly property color side: "#2c2c2e"        // sidebar
    readonly property color surface: "#262626"
    readonly property color raised: "#333335"
    readonly property color hover: Qt.rgba(1, 1, 1, 0.07)
    readonly property color press: Qt.rgba(1, 1, 1, 0.12)
    readonly property color sel: Qt.rgba(1, 1, 1, 0.18)     // selected sidebar row
    readonly property color line: Qt.rgba(1, 1, 1, 0.10)    // radar rings, group outlines
    readonly property color sep: "#000000"                   // window hairlines
    readonly property color text: "#ececec"
    readonly property color dim: "#b2b2b2"
    readonly property color faint: "#8c8d8e"
    readonly property color accent: "#5a9af8"                // AirDrop blue (glyph + link)
    readonly property color sys: "#1c97ff"                   // sidebar icons
    readonly property color ok: "#32d74b"
    readonly property color warn: "#ffb340"
    readonly property color bad: "#ff6961"
    readonly property color glass: Qt.rgba(1, 1, 1, 0.08)    // flat raised control
    readonly property color glassHover: Qt.rgba(1, 1, 1, 0.13)
    readonly property color popup: "#3a3a3c"
    readonly property int tXs: 11
    readonly property int tSm: 12
    readonly property int tMd: 13
    readonly property int tLg: 15
    function sym(name) { return Qt.resolvedUrl("../../assets/sf/" + name + ".svg"); }
}
