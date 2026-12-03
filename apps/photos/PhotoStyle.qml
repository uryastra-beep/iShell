pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Singleton {
    id: s
    property var copiedEdits: null   // "Copiar ediciones" of the photo editor
    property string mode: Quickshell.env("ISHELL_PHOTOS_THEME") || "auto"
    readonly property bool dark: mode === "dark" || (mode === "auto" && Theme.dark)
    readonly property color canvas: dark ? "#1e1e1e" : "#f7f8f8"
    readonly property color toolbar: dark ? "#242424" : "#fcfcfc"
    readonly property color sidebar: dark ? "#1e1e1e" : "#f6f5f4"
    readonly property color inset: dark ? "#1d1d1d" : "#f8f9f8"
    readonly property color text: dark ? "#f2f2f2" : "#202022"
    readonly property color secondary: dark ? "#ababab" : "#858587"
    readonly property color icon: dark ? "#e5e5e5" : "#555557"
    readonly property color selection: dark ? "#383838" : "#e9e9ec"
    readonly property color hover: dark ? "#303030" : "#efeff1"
    readonly property color pressed: dark ? "#494949" : "#d4d5d8"
    readonly property color line: dark ? "#454545" : "#dedee2"
    readonly property color capsule: dark ? "#323232" : "#ffffff"
    readonly property color accent: dark ? "#0a9aff" : "#007aff"
    readonly property color panel: dark ? "#f02b2b2b" : "#f8fbfbfd"
    readonly property color skeleton: dark ? "#303030" : "#e9e9ed"
    function setMode(value) {
        if (["auto", "light", "dark"].indexOf(value) < 0) return;
        mode = value;
        settings.setText(JSON.stringify({appearance: value}) + "\n");
    }
    FileView {
        id: settings
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/ishell/photos.json"
        printErrors: false
        onLoaded: {
            if (Quickshell.env("ISHELL_PHOTOS_THEME")) return;
            try { const m = JSON.parse(text()).appearance; if (["auto", "light", "dark"].indexOf(m) >= 0) s.mode = m; } catch (e) {}
        }
    }
}
