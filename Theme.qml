pragma Singleton
import QtQuick

// Design tokens for the macOS look. One place, so every module stays consistent.
QtObject {
    // ---- type: SF Pro is not available on Linux, so fall back to the closest installed faces
    readonly property string fontFamily: {
        const installed = Qt.fontFamilies();
        for (const name of ["SF Pro Text", "Inter", "Rubik"])
            if (installed.indexOf(name) >= 0) return name;
        return "sans-serif";
    }
    readonly property string iconFont: "Iosevka Nerd Font"
    readonly property int textSize: 13          // menu bar / controls
    readonly property int smallSize: 11

    // ---- colour: follows Settings.appearance ("auto" counts as dark)
    readonly property bool dark: Settings.appearance !== "light"
    readonly property color fg: dark ? "#f5f5f7" : "#1d1d1f"
    readonly property color fgDim: dark ? Qt.rgba(1, 1, 1, 0.60) : Qt.rgba(0, 0, 0, 0.55)
    readonly property color hairline: dark ? Qt.rgba(1, 1, 1, 0.10) : Qt.rgba(0, 0, 0, 0.12)
    readonly property color hover: dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.08)
    readonly property color pressed: dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.14)
    // menu rows, from Apple's macOS 27 UI Kit (Menus, Regular): label 96% white / #363636, disabled #4C4C4C-ish, hover #0069F9
    readonly property color menuText: dark ? Qt.rgba(1, 1, 1, 0.96) : "#363636"
    readonly property color menuDisabled: dark ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(0, 0, 0, 0.30)
    readonly property color menuSep: dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.07)
    readonly property color menuHover: "#0069f9"
    // frosted glass tint: white in light mode, black in dark mode (the blur comes from the shader / compositor)
    readonly property color glass: dark ? Qt.rgba(0.06, 0.06, 0.07, 0.56) : Qt.rgba(1, 1, 1, 0.58)
    // the thin outline: white on dark glass, black on light glass
    readonly property color glassEdge: dark ? Qt.rgba(1, 1, 1, 0.34) : Qt.rgba(0, 0, 0, 0.22)
    readonly property color blue: "#0a84ff"
    readonly property color green: "#30d158"
    readonly property color orange: "#ff9f0a"
    readonly property color red: "#ff453a"

    // ---- menu bar text over the wallpaper (transparent style): dark text on a bright wallpaper, light on a dark one
    property real barLuma: 0.3                       // set by modules/MenuBar.qml from the wallpaper
    readonly property bool barOnLight: Settings.menuBarStyle === "transparent" && barLuma > 0.58
    readonly property color barFg: barOnLight ? Qt.rgba(0, 0, 0, 0.85) : (Settings.menuBarStyle === "transparent" ? "#ffffff" : fg)
    readonly property color barSel: barOnLight ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.20)
    readonly property color barHover: barOnLight ? Qt.rgba(0, 0, 0, 0.04) : Qt.rgba(1, 1, 1, 0.10)

    // ---- metrics
    readonly property int menuBarHeight: 24
    readonly property int itemRadius: 6

    // ---- motion (ms)
    readonly property int fast: 120
    readonly property int normal: 180
    readonly property int slow: 240
}
