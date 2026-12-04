pragma Singleton
import QtQuick
import "../../"

// Airdrop = macOS Finder > AirDrop, dark. Every value is the one measured from the reference screenshots
// (Finder > AirDrop window measurements). 1 px = 1 pt here.
QtObject {
    readonly property string font: Theme.fontFamily
    readonly property color bg: "#1e1e26"          // content (navy, measured on the 2026-12-03 reference)
    readonly property color bar: "#1e1e26"         // toolbar (flat, same as content)
    readonly property color side: "#21242f"        // sidebar
    readonly property color surface: "#252631"
    readonly property color raised: "#2d2f3d"
    readonly property color hover: Qt.rgba(1, 1, 1, 0.07)
    readonly property color press: Qt.rgba(1, 1, 1, 0.12)
    readonly property color sel: Qt.rgba(1, 1, 1, 0.18)     // selected sidebar row
    readonly property color line: Qt.rgba(1, 1, 1, 0.062)    // radar rings, group outlines
    readonly property color sep: "#15161d"                   // window hairlines
    readonly property color text: "#ececf2"
    readonly property color dim: "#b4b6c6"
    readonly property color faint: "#8b8e9f"
    readonly property color accent: "#7f8df5"                // periwinkle (links, progress, selection)
    readonly property color sys: "#7782d6"                   // sidebar icons (reference: #4c5182..#5560af, lifted for contrast)
    readonly property color ok: "#32d74b"
    readonly property color warn: "#ffb340"
    readonly property color bad: "#ff6961"
    readonly property color glass: Qt.rgba(1, 1, 1, 0.08)    // flat raised control
    readonly property color glassHover: Qt.rgba(1, 1, 1, 0.13)
    readonly property color popup: "#34364a"
    readonly property color selA: "#2b304a"                  // selected sidebar row gradient (left)
    readonly property color selB: "#35365c"                  // (right)
    readonly property color selEdge: Qt.rgba(0.62, 0.66, 1, 0.38)
    readonly property int tXs: 11
    readonly property int tSm: 12
    readonly property int tMd: 13
    readonly property int tLg: 15
    function sym(name) { return Qt.resolvedUrl("../../assets/sf/" + name + ".svg"); }
}
