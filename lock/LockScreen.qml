import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Io

// One screen of the IShell lock, copied from the iPhone's lock screen (iOS 27): the wallpaper sharp, the date over a
// tall glass clock, the home indicator at the bottom. Face ID runs on its own; a key press (or a failed scan) brings up
// the password pill. Unlocking slides the whole screen up, like the swipe on the phone, over a snapshot of the desktop.
// Geometry (pt of the 390x844 phone, from the recording): date centre y=102, clock y=123..437 (313 tall), indicator y=832.
Item {
    id: ui

    required property var app
    property string screenName: ""

    readonly property real s: height / 844
    readonly property real ox: (width - 390 * s) / 2          // left edge of the 390-pt phone column, centred on the screen
    readonly property bool failed: app.state === "fail"
    readonly property bool busy: app.state === "auth"
    readonly property bool done: app.state === "ok"
    // ---- music: while something plays (or is paused on a track) the lock shows the iPhone's music layout
    readonly property var player: {
        const l = Mpris.players.values;
        for (const p of l) if (p.isPlaying) return p;
        for (const p of l) if (p.trackTitle !== "") return p;
        return null;
    }
    readonly property bool music: player !== null
    FrameAnimation { running: ui.player !== null && ui.player.isPlaying && ui.music; onTriggered: ui.player.positionChanged() }
    function mmss(t) { const x = Math.max(0, Math.floor(t)); return Math.floor(x / 60) + ":" + ("0" + (x % 60)).slice(-2); }
    // artwork: remote urls (Spotify) are fetched into the run dir first
    property string artLocal: ""
    readonly property string artUrl: player ? player.trackArtUrl : ""
    readonly property string artPath: app.runDir + "/art-" + screenName + ".jpg"
    onArtUrlChanged: {
        if (artUrl.indexOf("http") === 0) { artDl.command = ["curl", "-sL", "--max-time", "8", "-o", artPath, artUrl]; artDl.running = false; artDl.running = true; }
        else artLocal = artUrl;
    }
    Process { id: artDl; onExited: ui.artLocal = "file://" + ui.artPath + "?" + Date.now() }
    property bool passcode: Quickshell.env("ISHELL_LOCK_PAD") === "1"           // the passcode pad is up (any key, a click, or Face ID not matching)
    readonly property bool engaged: passcode || app.password.length > 0 || busy || failed
    property string flashKey: ""
    Connections { target: ui.app; function onFaceChanged() { if (ui.app.face === "fail") ui.passcode = true; } }
    Timer { id: flashT; interval: 130; onTriggered: ui.flashKey = "" }
    property bool entered: false
    property bool flashOn: false                    // lock screen flashlight
    function shutter() {                             // lock screen camera: one webcam photo into ~/Imágenes/Camera Roll
        shutterAnim.restart();
        Quickshell.execDetached([Quickshell.shellPath("../scripts/lock-photo.sh")]);
    }

    readonly property color ink: "white"
    readonly property string fontText: "SF Pro Text"
    readonly property string fontDisplay: "SF Pro Display"

    focus: true
    Component.onCompleted: { forceActiveFocus(); entered = true; if (app.face === "scan") islandOn = true; }

    // ---- input
    Keys.onPressed: event => {
        ui.passcode = true;
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            app.submit();
        } else if (event.key === Qt.Key_Backspace) {
            if (app.state === "auth") return;
            app.password = (event.modifiers & Qt.ControlModifier) ? "" : app.password.slice(0, -1);
        } else if (event.key === Qt.Key_Escape) {
            if (app.password.length === 0 && app.testMode) app.quit();
            else if (app.state !== "auth") app.password = "";
        } else if (event.text.length > 0 && event.text.charCodeAt(0) >= 32 && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            if (app.state === "auth" || app.state === "ok") return;
            if (app.state === "fail") app.state = "idle";
            app.password += event.text;
            if (event.text >= "0" && event.text <= "9") { ui.flashKey = event.text; flashT.restart(); }
        }
        event.accepted = true;
    }
    MouseArea { anchors.fill: parent; onClicked: { ui.passcode = true; ui.forceActiveFocus(); } }

    // ---- the desktop as it was (what the lock slides away from)
    Rectangle { anchors.fill: parent; color: "black" }
    Image {
        anchors.fill: parent
        source: ui.screenName !== "" ? "file://" + app.runDir + "/" + ui.screenName + ".png" : ""
        fillMode: Image.PreserveAspectCrop
        cache: false
    }

    // ---- the lock screen itself; slides in from the top at the start and up on unlock
    Item {
        id: view
        width: parent.width
        height: parent.height
        y: ui.entered && !app.unlocking ? 0 : -height
        Behavior on y { NumberAnimation { duration: app.unlocking ? 480 : 420; easing.type: app.unlocking ? Easing.InCubic : Easing.OutCubic } }

        Rectangle { anchors.fill: parent; color: "#1c1c1e" }
        Image {
            id: wall
            anchors.fill: parent
            source: app.wallpaper !== "" ? "file://" + app.wallpaper : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
        Rectangle { anchors.fill: parent; color: "black"; opacity: ui.engaged ? 0.28 : 0.10; Behavior on opacity { NumberAnimation { duration: 300 } } }

        // ---- status bar (top right): Wi-Fi, like the phone's
        Image {
            x: parent.width - width - 22 * ui.s
            y: 25 * ui.s - height / 2
            source: ("file://" + Quickshell.shellPath("../assets/sf/wifi.svg"))
            sourceSize: Qt.size(48, 48)
            width: 20 * ui.s; height: 20 * ui.s
            fillMode: Image.PreserveAspectFit
            opacity: 0.95
        }

        // ---- date and clock
        SystemClock { id: clk; precision: SystemClock.Minutes }
        Text {
            id: dateText
            opacity: ui.engaged || ui.music ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.horizontalCenter: parent.horizontalCenter
            y: 102 * ui.s - height / 2
            readonly property string raw: Qt.locale("es_MX").toString(clk.date, "ddd d MMM").replace(/\./g, "")
            text: raw.charAt(0).toUpperCase() + raw.slice(1)
            color: ui.ink
            font.family: ui.fontText
            font.pixelSize: 21 * ui.s
            font.weight: Font.DemiBold
        }
        ClockIOS {
            id: clock
            opacity: ui.engaged || ui.music ? 0 : 1
            y: (ui.engaged ? 90 : 119) * ui.s
            Behavior on opacity { NumberAnimation { duration: 240; easing.type: Easing.OutCubic } }
            anchors.horizontalCenter: parent.horizontalCenter
            width: 390 * ui.s
            height: 320 * ui.s
            now: clk.date
            backdrop: wall
        }

        // ---- music layout (copied from the iPhone): compact time + date, artwork, glass card with progress and controls
        Item {
            id: mus
            anchors.fill: parent
            opacity: ui.music && !ui.engaged ? 1 : 0
            visible: opacity > 0.01
            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            readonly property real cardW: 369 * ui.s
            readonly property real cardX: (width - cardW) / 2

            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 103 * ui.s - height / 2
                spacing: 18 * ui.s
                Text { text: (clk.date.getHours() % 12 || 12) + ":" + ("0" + clk.date.getMinutes()).slice(-2); color: "white"
                       font.family: ui.fontDisplay; font.pixelSize: 25 * ui.s; font.weight: Font.Bold }
                Text { text: dateText.text; color: Qt.rgba(1, 1, 1, 0.68)
                       font.family: ui.fontDisplay; font.pixelSize: 25 * ui.s; font.weight: Font.DemiBold }
            }

            // artwork 369 square, radius ~34
            Item {
                id: artBox
                x: mus.cardX; y: 156 * ui.s
                width: mus.cardW; height: mus.cardW
                Image { id: artImg; anchors.fill: parent; visible: false; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false
                        source: ui.artLocal }
                Rectangle { id: artMask; anchors.fill: parent; radius: 34 * ui.s; layer.enabled: true; visible: false }
                Rectangle { anchors.fill: parent; radius: 34 * ui.s; color: Qt.rgba(1, 1, 1, 0.10); visible: artImg.status !== Image.Ready }
                MultiEffect { anchors.fill: parent; source: artImg; maskEnabled: true; maskSource: artMask; visible: artImg.status === Image.Ready }
            }

            // glass card
            Item {
                id: card
                x: mus.cardX; y: 572 * ui.s
                width: mus.cardW; height: 143 * ui.s
                Rectangle { anchors.fill: parent; radius: 25 * ui.s; color: Qt.rgba(0.16, 0.16, 0.17, 0.66)
                            border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14) }
                Text { x: 20 * ui.s; width: parent.width - 40 * ui.s; y: 23 * ui.s - height / 2; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                       text: ui.player ? ui.player.trackTitle : ""; color: "white"; font.family: ui.fontText; font.pixelSize: 21 * ui.s; font.weight: Font.DemiBold }
                Text { x: 20 * ui.s; width: parent.width - 40 * ui.s; y: 45 * ui.s - height / 2; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                       text: ui.player ? ui.player.trackArtist : ""; color: Qt.rgba(1, 1, 1, 0.55); font.family: ui.fontText; font.pixelSize: 19 * ui.s }
                Text { x: 14 * ui.s; y: 66 * ui.s - height / 2; text: ui.player ? ui.mmss(ui.player.position) : "0:00"; color: Qt.rgba(1, 1, 1, 0.55)
                       font.family: ui.fontText; font.pixelSize: 11.5 * ui.s; font.weight: Font.Medium }
                Text { anchors.right: parent.right; anchors.rightMargin: 14 * ui.s; y: 66 * ui.s - height / 2
                       text: ui.player && ui.player.length > 0 ? "-" + ui.mmss(ui.player.length - ui.player.position) : ""; color: Qt.rgba(1, 1, 1, 0.55)
                       font.family: ui.fontText; font.pixelSize: 11.5 * ui.s; font.weight: Font.Medium }
                Rectangle {
                    x: 62 * ui.s; y: 66 * ui.s - height / 2; width: parent.width - 124 * ui.s; height: 6 * ui.s; radius: height / 2
                    color: Qt.rgba(1, 1, 1, 0.26)
                    Rectangle { width: ui.player && ui.player.length > 0 ? parent.width * Math.min(1, ui.player.position / ui.player.length) : 0
                                height: parent.height; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.78) }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: 108 * ui.s - height / 2
                    spacing: 66 * ui.s
                    Repeater {
                        model: [{ i: "backward.fill", a: "prev", w: 36 }, { i: "pause.fill", a: "toggle", w: 26 }, { i: "forward.fill", a: "next", w: 36 }]
                        delegate: Item {
                            required property var modelData
                            width: 40 * ui.s; height: 30 * ui.s
                            Image { anchors.centerIn: parent; width: modelData.w * ui.s; height: 28 * ui.s; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(96, 96); mipmap: true
                                    source: ("file://" + Quickshell.shellPath("../assets/sf/" + (modelData.a === "toggle" && ui.player && ui.player.isPlaying ? "pause.fill" : modelData.a === "toggle" ? "play.fill" : modelData.i) + ".svg")) }
                            MouseArea { anchors { fill: parent; margins: -14 * ui.s } onClicked: { if (!ui.player) return; if (modelData.a === "toggle") ui.player.togglePlaying(); else if (modelData.a === "next") ui.player.next(); else ui.player.previous(); } }
                        }
                    }
                }
            }
            // Focus label (shown while Do Not Disturb is on)
            Row {
                visible: app.dnd
                anchors.horizontalCenter: parent.horizontalCenter
                y: 764 * ui.s - height / 2
                spacing: 8 * ui.s
                Image { width: 20 * ui.s; height: 20 * ui.s; source: ("file://" + Quickshell.shellPath("../assets/sf/moon.fill.svg")); sourceSize: Qt.size(48, 48); anchors.verticalCenter: parent.verticalCenter; opacity: 0.9 }
                Text { text: "No molestar"; color: "white"; font.family: ui.fontText; font.pixelSize: 19 * ui.s; font.weight: Font.Medium }
            }
        }

        // ---- passcode pad (copied from the iPhone): prompt, dots, 3x4 keys, Cancelar / Eliminar. Geometry from the recording (pt).
        Item {
            id: pad
            anchors.fill: parent
            opacity: ui.engaged ? 1 : 0
            visible: opacity > 0.01
            transform: Translate { y: ui.engaged ? 0 : 24 * ui.s; Behavior on y { NumberAnimation { duration: 300; easing.type: Easing.OutCubic } } }
            Behavior on opacity { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
            property real shake: 0
            SequentialAnimation {
                running: ui.failed
                NumberAnimation { target: pad; property: "shake"; to: -14 * ui.s; duration: 50 }
                NumberAnimation { target: pad; property: "shake"; to: 14 * ui.s; duration: 70 }
                NumberAnimation { target: pad; property: "shake"; to: -9 * ui.s; duration: 60 }
                NumberAnimation { target: pad; property: "shake"; to: 9 * ui.s; duration: 60 }
                NumberAnimation { target: pad; property: "shake"; to: 0; duration: 50 }
            }
            Text {
                x: (parent.width - width) / 2 + pad.shake
                y: 144 * ui.s - height / 2
                width: 350 * ui.s
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.WordWrap
                text: ui.failed ? "Contraseña incorrecta" : ui.busy ? "Verificando…" : app.face === "scan" ? "Mira el equipo o escribe tu contraseña" : "Escribe tu contraseña"
                color: "white"
                font.family: ui.fontText; font.pixelSize: 17 * ui.s; font.weight: Font.Medium
            }
            Row {
                x: (parent.width - width) / 2 + pad.shake
                y: 207 * ui.s - height / 2
                spacing: 23 * ui.s
                Repeater {
                    model: Math.max(4, Math.min(app.password.length, 14))
                    delegate: Rectangle {
                        required property int index
                        width: 14 * ui.s; height: width; radius: width / 2
                        color: index < app.password.length ? "white" : "transparent"
                        border.width: 1.6 * ui.s; border.color: "white"
                        Behavior on color { ColorAnimation { duration: 90 } }
                    }
                }
            }
            Repeater {
                model: [["1", "", 0, 0], ["2", "ABC", 1, 0], ["3", "DEF", 2, 0], ["4", "GHI", 0, 1], ["5", "JKL", 1, 1], ["6", "MNO", 2, 1],
                        ["7", "PQRS", 0, 2], ["8", "TUV", 1, 2], ["9", "WXYZ", 2, 2], ["0", "", 1, 3]]
                delegate: PasscodeKey {
                    required property var modelData
                    s: ui.s
                    digit: modelData[0]
                    letters: modelData[1]
                    flash: ui.flashKey === modelData[0]
                    x: (parent.width - width) / 2 + (modelData[2] - 1) * 104 * ui.s
                    y: (319 + modelData[3] * 97) * ui.s - height / 2
                    onTapped: { if (app.state === "auth" || app.state === "ok") return; if (app.state === "fail") app.state = "idle"; app.password += modelData[0]; }
                }
            }
            Text {
                x: parent.width / 2 + 104 * ui.s - width / 2
                y: 778 * ui.s - height / 2
                text: app.password.length > 0 ? "Eliminar" : "Cancelar"
                color: "white"
                font.family: ui.fontText; font.pixelSize: 17 * ui.s; font.weight: Font.Medium
                MouseArea {
                    anchors { fill: parent; margins: -12 }
                    onClicked: { if (app.password.length > 0) app.password = app.password.slice(0, -1); else ui.passcode = false; }
                }
            }
        }

        // ---- notifications (iOS 27 kit, collapsed list: banners 370 wide at x 16, corners 22, padding 12/14, icon 38, gap 8)
        Column {
            x: ui.ox + 15.5 * ui.s; y: 431 * ui.s; width: 359 * ui.s
            spacing: 8 * ui.s
            opacity: ui.engaged || ui.music ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: 250 } }
            Repeater {
                model: ui.engaged || ui.music ? [] : (ui.app.notifs || []).slice(0, 3)
                delegate: Rectangle {
                    id: banner
                    required property var modelData
                    width: parent.width; height: 62 * ui.s; radius: 22 * ui.s
                    color: Qt.rgba(0.10, 0.10, 0.12, 0.42)
                    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
                    Rectangle {
                        x: 14 * ui.s; y: 12 * ui.s; width: 38 * ui.s; height: 38 * ui.s; radius: 9 * ui.s
                        color: Qt.rgba(1, 1, 1, 0.16)
                        Image {
                            anchors.fill: parent; visible: status === Image.Ready
                            source: banner.modelData.icon || ""; sourceSize: Qt.size(96, 96); fillMode: Image.PreserveAspectFit; asynchronous: true
                        }
                        Text {
                            anchors.centerIn: parent; visible: !banner.modelData.icon
                            text: (banner.modelData.app || "?").charAt(0).toUpperCase(); color: "white"
                            font.family: ui.fontText; font.pixelSize: 17 * ui.s; font.weight: Font.DemiBold
                        }
                    }
                    Column {
                        x: 62 * ui.s; y: 12 * ui.s; width: parent.width - 62 * ui.s - 14 * ui.s
                        Text {
                            width: parent.width - 52 * ui.s; text: banner.modelData.summary || banner.modelData.app; elide: Text.ElideRight
                            color: "white"; font.family: ui.fontText; font.pixelSize: 15 * ui.s; font.weight: Font.DemiBold
                            Text {
                                anchors { left: parent.right; leftMargin: 6 * ui.s; baseline: parent.baseline }
                                text: { const m = Math.max(0, Math.round((Date.now() - banner.modelData.time) / 60000)); return m < 1 ? "now" : m < 60 ? m + "m ago" : Math.floor(m / 60) + "h ago"; }
                                color: Qt.rgba(1, 1, 1, 0.6); font.family: ui.fontText; font.pixelSize: 13 * ui.s
                            }
                        }
                        Text {
                            width: parent.width; text: banner.modelData.body; elide: Text.ElideRight; maximumLineCount: 1
                            color: Qt.rgba(1, 1, 1, 0.86); font.family: ui.fontText; font.pixelSize: 15 * ui.s
                            visible: text !== ""
                        }
                    }
                }
            }
        }

        // ---- lock screen controls (kit: two 58 circles, 46 from the side edges, 50 from the bottom)
        Repeater {
            model: [{ key: "flash", x: 44.6 }, { key: "camera", x: 390 - 44.6 - 56.2 }]
            delegate: Rectangle {
                id: ctl
                required property var modelData
                x: ui.ox + modelData.x * ui.s; y: 739 * ui.s
                width: 56.2 * ui.s; height: 56.2 * ui.s; radius: width / 2
                z: 60
                opacity: ui.engaged ? 0 : 1
                Behavior on opacity { NumberAnimation { duration: 250 } }
                color: modelData.key === "flash" && ui.flashOn ? "#f9f9f9" : Qt.rgba(1, 1, 1, 0.16)
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.16)
                scale: cm.pressed ? 1.12 : 1
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                Image {
                    anchors.centerIn: parent; width: 24 * ui.s; height: 24 * ui.s
                    source: "file://" + Quickshell.shellPath("../assets/sf/" + (ctl.modelData.key === "flash" ? (ui.flashOn ? "flashlight.on.fill" : "flashlight.off.fill") : "camera.fill") + ".svg")
                    sourceSize: Qt.size(64, 64); fillMode: Image.PreserveAspectFit
                    layer.enabled: ctl.modelData.key === "flash" && ui.flashOn
                    layer.effect: MultiEffect { colorization: 1.0; colorizationColor: "#1c1c1e" }
                }
                MouseArea {
                    id: cm; anchors.fill: parent
                    onClicked: {
                        if (ctl.modelData.key === "flash") ui.flashOn = !ui.flashOn;
                        else ui.shutter();
                    }
                }
            }
        }
        // the flashlight (the whole screen goes white) and the camera shutter
        Rectangle { anchors.fill: parent; z: 50; color: "white"; opacity: ui.flashOn ? 0.97 : 0; visible: opacity > 0.01; Behavior on opacity { NumberAnimation { duration: 180 } } }
        Rectangle { id: shutterFx; anchors.fill: parent; z: 55; color: "white"; opacity: 0; visible: opacity > 0.01 }
        NumberAnimation { id: shutterAnim; target: shutterFx; property: "opacity"; from: 0.9; to: 0; duration: 380; easing.type: Easing.OutQuad }

        // ---- home indicator
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 832 * ui.s - height / 2
            width: 139 * ui.s; height: Math.max(4, 4.5 * ui.s); radius: height / 2
            color: "white"
            opacity: 0.92
        }
    }

    // ---- Face ID: the animation shows in the island's place (a black island card at the top), like the Dynamic Island on the phone
    property bool islandOn: false
    Connections {
        target: ui.app
        function onFaceChanged() {
            if (ui.app.face === "scan" || ui.app.face === "ok") { ui.islandOn = true; islandOff.stop(); }
            else if (ui.app.face === "fail") { ui.islandOn = true; islandOff.restart(); }
        }
    }
    Timer { id: islandOff; interval: 900; onTriggered: ui.islandOn = false }
    Rectangle {
        id: island
        z: 20
        anchors.horizontalCenter: parent.horizontalCenter
        y: 8
        width: ui.islandOn ? 148 : 126
        height: ui.islandOn ? 150 : 34
        radius: ui.islandOn ? 38 : 17
        color: "black"
        opacity: ui.islandOn ? 1 : 0
        visible: opacity > 0.01
        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on height { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180 } }
        FaceGlyph {
            anchors.centerIn: parent
            opacity: ui.islandOn ? 1 : 0
            phase: ui.app.face === "scan" ? "glyph" : ui.app.face === "ok" ? "unlocked" : ui.app.face === "fail" ? "fail" : "none"
        }
    }
}
