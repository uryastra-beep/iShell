import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Networking
import Quickshell.Services.Pipewire
import Quickshell.Services.Mpris
import "../../"
import "../../components"

// Control Center, macOS 27 "Golden Gate" layout (measured from 512pixels' screenshot): no panel behind it, every tile is its
// own Liquid Glass piece. Wi-Fi and Bluetooth pills on the left with Now Playing beside them, Screenshot with the Stage Manager and
// Screen Mirroring circles, then Dark Mode, a dimmed Hide-Dock circle and Focus, the Display and Sound sliders and "Edit Controls".
// The iPhone layout stays in ControlCenter.qml; Settings > Control Center picks between them (control.layout = "mac" | "iphone").
// Stage Manager, Screen Mirroring and the dock circle have no equivalent on this compositor: drawn but dimmed.
Item {
    id: m
    readonly property real innerW: 316
    width: innerW
    height: 478
    signal done()
    signal request(string name)

    // from PopupLayer: the screen capture, this item's top-left on the screen, the screen size
    property var backdrop: null
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screenSize: Qt.vector2d(1920, 1080)

    readonly property real gap: 10
    readonly property real half: (innerW - gap) / 2
    readonly property real rowH: 64
    readonly property color blue: "#1687ff"

    // ---------------------------------------------------------------- state
    PwObjectTracker { objects: [Pipewire.defaultAudioSink] }
    readonly property var sink: Pipewire.defaultAudioSink
    readonly property var player: {
        const l = Mpris.players.values;
        for (const p of l) if (p.isPlaying) return p;
        return l.length ? l[0] : null;
    }
    readonly property bool wifiOn: Networking.wifiEnabled
    readonly property bool btOn: Sys.btAdapter ? Sys.btAdapter.enabled : false

    property real brightness: -1
    Process {
        running: true; command: ["brightnessctl", "-m"]
        stdout: StdioCollector { onStreamFinished: { const f = this.text.trim().split(","); const p = f.length >= 4 ? parseInt(f[3]) : NaN; if (!isNaN(p)) m.brightness = p / 100; } }
    }
    property real pendingBrightness: -1
    Timer { id: briTimer; interval: 70; onTriggered: if (m.pendingBrightness >= 0) Sys.run(["brightnessctl", "-n2", "set", Math.round(m.pendingBrightness * 100) + "%"]) }

    Component.onCompleted: { if (Sys.wifi) Sys.wifi.scannerEnabled = true; }
    Component.onDestruction: if (Sys.wifi) Sys.wifi.scannerEnabled = false

    // ---------------------------------------------------------------- tiles
    // (plain Repeaters over CCGlass pieces: inline components that extend another component did not load in the live shell)
    function pillTap(id) {
        if (id === "wifi") Networking.wifiEnabled = !Networking.wifiEnabled;
        else if (id === "bt") { if (Sys.btAdapter) Sys.btAdapter.enabled = !Sys.btAdapter.enabled; }
        else if (id === "screenshot") { m.dismiss(); Sys.screenshot("--full"); }
        else if (id === "focus") Settings.set("notifications.dnd", !Settings.notifDnd);
    }
    readonly property var pills: [
        { id: "wifi", x: 0, y: 0, name: "Wi-Fi", icon: "wifi", mask: "", on: wifiOn, color: "#1687ff",
          sub: !wifiOn ? "Off" : Sys.currentNetwork ? Sys.currentNetwork.name : "Not Connected" },
        { id: "bt", x: 0, y: 74, name: "Bluetooth", icon: "", mask: Qt.resolvedUrl("../../assets/bluetooth.png"), on: btOn, color: "#1687ff",
          sub: !btOn ? "Off" : Sys.btConnected.length ? (Sys.btConnected[0].name || Sys.btConnected[0].deviceName) : "On" },
        { id: "screenshot", x: 0, y: 148, name: "Screenshot", icon: "camera", mask: "", on: false, color: "#1687ff", sub: "Capture screen" },
        { id: "focus", x: half + gap, y: 222, name: "Focus", icon: "moon.fill", mask: "", on: Settings.notifDnd, color: "#7a5cff",
          sub: Settings.notifDnd ? "Do Not Disturb" : "" }
    ]
    readonly property var rounds: [
        { id: "stage", x: half + gap, y: 148, icon: "sidebar.left", avail: false },
        { id: "mirror", x: innerW - rowH, y: 148, icon: "rectangle.on.rectangle", avail: false },
        { id: "dark", x: 0, y: 222, icon: "circle.lefthalf.filled", avail: true, on: Theme.dark },
        { id: "dock", x: rowH + 25, y: 222, icon: "menubar.dock.rectangle", avail: false }
    ]
    // Static model on purpose: when it also carried the live value, every brightness/volume change rebuilt the Repeater, destroyed the
    // slider under the pointer and ended the drag after the first move. Live data is read inside the delegate instead.
    readonly property var sliders: [
        { id: "display", y: 296, title: "Display" },
        { id: "sound", y: 372, title: "Sound" }
    ]
    function sliderMoved(id, v) {
        if (id === "display") { brightness = v; pendingBrightness = v; briTimer.restart(); }
        else if (sink && sink.audio) { sink.audio.volume = v; sink.audio.muted = false; }
    }

    // Wi-Fi, Bluetooth, Screenshot, Focus: round button + name + status
    Repeater {
        model: m.pills
        delegate: CCGlass {
            id: pt
            required property var modelData
            root: m
            x: modelData.x; y: modelData.y; width: m.half; height: m.rowH
            Rectangle {   // the round glyph button
                id: pdot
                x: 14; y: (pt.height - height) / 2; width: 34; height: 34; radius: 17
                color: pt.modelData.on ? pt.modelData.color : Qt.rgba(1, 1, 1, 0.16)
                Behavior on color { ColorAnimation { duration: 160 } }
                CCIcon { anchors.centerIn: parent; visible: pt.modelData.icon !== ""; name: pt.modelData.icon; size: 16 }
                CCMask { anchors.centerIn: parent; visible: pt.modelData.mask !== ""; source: pt.modelData.mask; size: 16 }
            }
            Column {
                x: 14 + 34 + 10; y: (pt.height - height) / 2; width: pt.width - x - 8
                CCText { width: parent.width; text: pt.modelData.name; font.pixelSize: 12; font.weight: Font.DemiBold }
                CCText { width: parent.width; visible: pt.modelData.sub !== ""; text: pt.modelData.sub; font.pixelSize: 11; color: Theme.fgDim }
            }
            MouseArea { anchors.fill: parent; onClicked: m.pillTap(pt.modelData.id) }
        }
    }

    CCGlass {   // Now Playing
        id: np
        root: m
        x: m.half + m.gap; y: 0; width: m.half; height: 138; clip: true
        Rectangle { x: 12; y: 12; width: 34; height: 34; radius: 8; color: Qt.rgba(1, 1, 1, 0.12); clip: true
            Image { anchors.fill: parent; visible: m.player !== null && m.player.trackArtUrl !== ""; source: m.player ? m.player.trackArtUrl : ""
                    fillMode: Image.PreserveAspectCrop; asynchronous: true } }
        Column {
            x: 12; y: 58; width: parent.width - 24
            CCText { width: parent.width; text: m.player ? (m.player.trackTitle || "Not Playing") : "Not Playing"; font.pixelSize: 12; font.weight: Font.DemiBold }
            CCText { width: parent.width; visible: m.player !== null && m.player.trackArtist !== ""; text: m.player ? m.player.trackArtist : ""; font.pixelSize: 11; color: Theme.fgDim }
        }
        Row {
            x: (np.width - width) / 2; y: np.height - height - 12
            spacing: 6; opacity: m.player ? 1 : 0.5
            Repeater {
                model: [{ i: "backward.fill", a: "prev" }, { i: "play.fill", a: "toggle" }, { i: "forward.fill", a: "next" }]
                delegate: Item {
                    required property var modelData
                    width: 36; height: 30
                    CCIcon { anchors.centerIn: parent; size: modelData.a === "toggle" ? 20 : 16
                             name: modelData.a === "toggle" && m.player && m.player.isPlaying ? "pause.fill" : modelData.i }
                    MouseArea { anchors.fill: parent; enabled: m.player !== null
                        onClicked: { if (modelData.a === "toggle") m.player.togglePlaying(); else if (modelData.a === "next") m.player.next(); else m.player.previous(); } }
                }
            }
        }
    }

    // circles: Stage Manager, Screen Mirroring, Dark Mode and a dock circle
    Repeater {
        model: m.rounds
        delegate: CCGlass {
            id: rt
            required property var modelData
            root: m
            x: modelData.x; y: modelData.y; width: m.rowH; height: m.rowH; radius: m.rowH / 2
            Rectangle { x: (rt.width - width) / 2; y: (rt.height - height) / 2; width: 38; height: 38; radius: 19
                        color: rt.modelData.on === true ? m.blue : "transparent"
                        CCIcon { anchors.centerIn: parent; name: rt.modelData.icon; size: 18; opacity: rt.modelData.avail ? 1 : 0.55 } }
            MouseArea { anchors.fill: parent; enabled: rt.modelData.avail
                        onClicked: if (rt.modelData.id === "dark") Settings.set("appearance", Theme.dark ? "light" : "dark") }
        }
    }

    // Display and Sound: title, then a pill that fills from the left
    Repeater {
        model: m.sliders
        delegate: CCGlass {
            id: st
            required property var modelData
            root: m
            readonly property bool isDisplay: modelData.id === "display"
            readonly property bool shown: isDisplay ? m.brightness >= 0 : true
            readonly property real val: isDisplay ? Math.max(0, m.brightness) : (m.sink && m.sink.audio ? Math.min(1, m.sink.audio.volume) : 0)
            readonly property string glyph: isDisplay ? "sun.max.fill" : (m.sink && m.sink.audio && m.sink.audio.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
            visible: shown
            x: 0; y: modelData.y; width: m.innerW; height: 66
            CCText { x: 16; y: 10; text: st.modelData.title; font.pixelSize: 12; font.weight: Font.DemiBold }
            Item {
                x: 12; y: 32; width: st.width - 24; height: 24
                Rectangle { anchors.fill: parent; radius: 12; color: Qt.rgba(1, 1, 1, 0.16) }
                Rectangle {
                    width: Math.max(24, parent.width * Math.max(0, Math.min(1, st.val))); height: parent.height; radius: 12
                    color: Qt.rgba(1, 1, 1, 0.94)
                }
                CCIcon { id: gl; x: 5; anchors.verticalCenter: parent.verticalCenter; name: st.glyph; size: 14; visible: false }
                MultiEffect { x: gl.x; y: gl.y; width: gl.width; height: gl.height; source: gl
                              colorization: 1.0; colorizationColor: "#5b5b60" }
                MouseArea {
                    anchors { fill: parent; topMargin: -8; bottomMargin: -8 }
                    preventStealing: true
                    cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    function setFrom(x) { m.sliderMoved(st.modelData.id, Math.max(0, Math.min(1, x / width))); }
                    onPressed: mouse => setFrom(mouse.x)
                    onPositionChanged: mouse => { if (pressed) setFrom(mouse.x); }
                }
            }
        }
    }

    // "Edit Controls" pill, centred under the sliders
    CCGlass {
        root: m
        x: (m.innerW - 104) / 2; y: 452; width: 104; height: 26; radius: 13
        CCText { x: (104 - width) / 2; y: (26 - height) / 2; text: "Edit Controls"; font.pixelSize: 11; font.weight: Font.Medium }
        MouseArea { anchors.fill: parent; onClicked: { Sys.openSettings("control"); m.done(); } }
    }
}
