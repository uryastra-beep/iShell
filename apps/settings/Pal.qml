pragma Singleton
import QtQuick
import Quickshell
import "../../"

// Colours of the settings window, light and dark like System Settings.
Singleton {
    id: p
    SystemClock { id: clock; precision: SystemClock.Minutes }

    readonly property bool dark: Settings.appearance === "dark"
        || (Settings.appearance === "auto" && (clock.date.getHours() >= 19 || clock.date.getHours() < 7))

    readonly property var accents: ({ blue: "#007aff", purple: "#a550a7", pink: "#f74f9e", red: "#ff5257",
                                      orange: "#f7821b", yellow: "#ffc600", green: "#62ba46", graphite: "#8c8c8c" })
    readonly property color accent: accents[Settings.accent] || accents.blue

    readonly property color sidebar: dark ? "#2b2927" : "#e9e5dc"
    readonly property color content: dark ? "#201f1e" : "#f6f4f0"
    readonly property color card: dark ? "#2d2c2b" : "#fbfaf8"
    readonly property color separator: dark ? "#3b3937" : "#e4e0d9"
    readonly property color text: dark ? "#f5f5f7" : "#1d1d1f"
    readonly property color dim: dark ? "#98989d" : "#6e6e73"
    readonly property color field: dark ? "#3a3836" : "#dedad2"
    readonly property color hover: dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.05)
    readonly property string font: Theme.fontFamily
}
