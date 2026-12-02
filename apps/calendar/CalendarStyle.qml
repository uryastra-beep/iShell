pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../../"

Singleton {
    id: s
    property string mode: Quickshell.env("ISHELL_CALENDAR_THEME") || "auto"
    property int weekStart:0
    function setWeekStart(value){if(value!==0&&value!==1)return;weekStart=value;save();}
    function save(){settings.setText(JSON.stringify({appearance:mode,weekStart:weekStart})+"\n");}
    readonly property bool dark: mode === "dark" || (mode === "auto" && Theme.dark)
    readonly property color canvas: dark ? "#282723" : "#ffffff"
    readonly property color toolbar: dark ? "#242424" : "#fcfcfc"
    readonly property color sidebar: dark ? "#181714" : "#ededed"
    readonly property color inset: dark ? "#1d1d1d" : "#f8f9f8"
    readonly property color text: dark ? "#f2f2f2" : "#202022"
    readonly property color secondary: dark ? "#ababab" : "#858587"
    readonly property color icon: dark ? "#e5e5e5" : "#555557"
    readonly property color selection: dark ? "#3c3c3e" : "#e5e5e7"
    readonly property color hover: dark ? "#303030" : "#efeff1"
    readonly property color pressed: dark ? "#494949" : "#d4d5d8"
    readonly property color line: dark ? "#454545" : "#dedee2"
    readonly property color capsule: dark ? "#323232" : "#ffffff"
    readonly property color accent: dark ? "#ff453a" : "#ff3b30"
    readonly property color panel: dark ? "#f02b2b2b" : "#f8fbfbfd"
    readonly property color skeleton: dark ? "#303030" : "#e9e9ed"
    function setMode(value) {
        if (["auto", "light", "dark"].indexOf(value) < 0) return;
        mode = value;
        save();
    }
    FileView {
        id: settings
        path: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/ishell/calendar.json"
        printErrors: false
        onLoaded: {
            if (Quickshell.env("ISHELL_CALENDAR_THEME")) return;
            try { const data=JSON.parse(text());if(data.weekStart===0||data.weekStart===1)s.weekStart=data.weekStart;const m = data.appearance; if (["auto", "light", "dark"].indexOf(m) >= 0) s.mode = m; } catch (e) {}
        }
    }
}
