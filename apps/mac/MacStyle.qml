pragma Singleton
import QtQuick
import Quickshell
import "../../"

// Shared look of the new Mac-style apps (Finder, Preview, TextEdit). Values measured from the user's
// macOS 26/27 reference photos (ref/user/*), Apple's Finder guide screenshot (ref/finder) and the macOS 27 UI Kit.
// Light measured: sidebar #ededed, selected sidebar row #e2e2e2, content #ffffff, capsule #fdfdfd.
// Dark from the kit: sidebar #0C0C0C@85%, content #1E1E1E.
Singleton {
    id: s
    // auto follows the shell, ISHELL_APP_THEME=light|dark forces one (used by the screen harness)
    readonly property string force: Quickshell.env("ISHELL_APP_THEME") || ""
    readonly property bool dark: force === "dark" || (force !== "light" && Theme.dark)
    readonly property string font: Theme.fontFamily

    readonly property color window: dark ? "#1e1e1e" : "#ffffff"
    readonly property color canvas: dark ? "#262626" : "#f4f4f4"        // behind PDF pages / image viewer
    readonly property color sidebar: dark ? "#141415" : "#ededed"
    readonly property color sidebarSel: dark ? Qt.rgba(1, 1, 1, 0.14) : "#e2e2e2"
    readonly property color sidebarHover: dark ? Qt.rgba(1, 1, 1, 0.06) : Qt.rgba(0, 0, 0, 0.04)
    readonly property color capsule: dark ? Qt.rgba(1, 1, 1, 0.09) : "#fdfdfd"
    readonly property color capsuleEdge: dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color capsuleHover: dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color segSel: dark ? Qt.rgba(1, 1, 1, 0.20) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color text: dark ? "#f2f2f7" : "#262626"
    readonly property color dim: dark ? "#9b9ba1" : "#8a8a8e"
    readonly property color icon: dark ? Qt.rgba(1, 1, 1, 0.90) : Qt.rgba(0, 0, 0, 0.68)
    readonly property color iconDim: dark ? Qt.rgba(1, 1, 1, 0.32) : Qt.rgba(0, 0, 0, 0.28)
    readonly property color sep: dark ? "#3d3d40" : "#dcdcdc"
    readonly property color accent: dark ? "#0a84ff" : "#007aff"
    readonly property color selRow: dark ? "#0a5fd1" : "#0b62e0"      // selected row in a list / name pill in icon view
    readonly property color stripe: dark ? Qt.rgba(1, 1, 1, 0.04) : Qt.rgba(0, 0, 0, 0.035)
    readonly property color field: dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color panel: dark ? Qt.rgba(0.17, 0.17, 0.18, 0.97) : Qt.rgba(0.97, 0.97, 0.97, 0.98)
    readonly property color panelEdge: dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.14)
    readonly property color scrim: dark ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.25)
    readonly property color danger: "#ff453a"
    readonly property color pageShadow: dark ? Qt.rgba(0, 0, 0, 0.55) : Qt.rgba(0, 0, 0, 0.22)
    readonly property int capH: 36
    readonly property int capR: 18
    readonly property var tagColors: [["Red", "#ff3b30"], ["Orange", "#ff9500"], ["Yellow", "#ffcc00"], ["Green", "#34c759"], ["Blue", "#007aff"], ["Purple", "#af52de"], ["Gray", "#8e8e93"]]
    function tagColor(name) { for (const t of tagColors) if (t[0] === name) return t[1]; return ""; }
    function sym(name) { return Qt.resolvedUrl("../../assets/sf/" + name + ".svg"); }
}
