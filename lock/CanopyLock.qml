import QtQuick
import QtQuick.Effects
import QtQuick.Shapes
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.UPower

// Canopy 2's lock screen look for iShell's lock (a style of lock/shell.qml; Face ID, PAM and the session lock are the lock's own).
// Layout measured from Canopy's official lock screenshot (3456 x 2234 = 1728 x 1117 pt): date centre y=119, glass clock digits
// y 152..270 (281 wide), widgets row y=314, music card 329 x 177 at y=701, password pill 158 x 26 at y=1003, caption y=1045,
// Face ID card 87 x 87 at the top. A look-alike written from scratch: the clock font (Apple's New York) is replaced by a serif that
// is installed here, and the clock is drawn as translucent "glass" text, not Canopy's rendered glass.
Item {
    id: ui

    required property var app
    property string screenName: ""

    readonly property real s: height / 1117
    // test mode shows the time and date of Canopy's official screenshot (Thu Oct 29, 1:23) so captures compare 1:1; ISHELL_LOCK_REALTIME=1 shows the real ones
    readonly property bool fixedTime: app.testMode && Quickshell.env("ISHELL_LOCK_REALTIME") !== "1"
    readonly property date shownDate: fixedTime ? new Date(2026, 9, 29, 1, 23) : clk.date
    // music card layout: the thumbnail card of Canopy's lock screenshot (329 x 177, art at the left) or, with the plugin option bigArt,
    // the "art expand" look (471 pt art + compact 329 x 139 card)
    readonly property bool bigArtOn: app.canopyBigArt
    readonly property bool frostGlass: app.canopyCardGlass !== "lens"
    readonly property bool failed: app.state === "fail"
    readonly property bool busy: app.state === "auth"
    readonly property string fontText: "SF Pro Text"
    // Apple's New York (installed from Apple's own download, developer.apple.com/fonts): the date uses the Large optical size, the clock the Extra Large one
    readonly property string fontSerif: "New York Large"
    readonly property string fontSerifBlack: "New York Large"

    // ---- music
    readonly property bool fakeMusic: app.testMode && Quickshell.env("ISHELL_LOCK_FAKEMUSIC") === "1"
    QtObject {
        id: fakePlayer
        property string trackTitle: "Leave The Door Open"
        property string trackArtist: "Bruno Mars"
        property string trackArtUrl: "file://" + Quickshell.shellPath("../assets/wallpapers/Golden-Gate-Day.jpg")
        property real length: 217
        property real position: 21
        property bool isPlaying: true
        function togglePlaying() {}
        function next() {}
        function previous() {}
    }
    readonly property var player: {
        if (fakeMusic) return fakePlayer;
        const l = Mpris.players.values;
        for (const p of l) if (p.isPlaying) return p;
        for (const p of l) if (p.trackTitle !== "") return p;
        return null;
    }
    readonly property bool music: player !== null
    FrameAnimation { running: ui.player !== null && ui.player.isPlaying; onTriggered: ui.player.positionChanged() }
    function mmss(t) { const x = Math.max(0, Math.floor(t)); return Math.floor(x / 60) + ":" + ("0" + (x % 60)).slice(-2); }
    property string artLocal: ""
    readonly property string artUrl: player ? player.trackArtUrl : ""
    readonly property string artPath: app.runDir + "/art-" + screenName + ".jpg"
    onArtUrlChanged: {
        if (artUrl.indexOf("http") === 0) { artDl.command = ["curl", "-sL", "--max-time", "8", "-o", artPath, artUrl]; artDl.running = false; artDl.running = true; }
        else artLocal = artUrl;
    }
    Process { id: artDl; onExited: ui.artLocal = "file://" + ui.artPath + "?" + Date.now() }

    // wallpaper: a plain file from settings.json, else the file iShell's wallpaper layer published for this screen
    property string publishedWall: ""
    FileView {
        path: ui.screenName !== "" ? Quickshell.env("HOME") + "/.cache/ishell/wallpaper/current_" + ui.screenName : ""
        onLoaded: ui.publishedWall = text().trim()
    }
    // test mode only: ISHELL_LOCK_FAKEWALL=/path/to/image.jpg shows that image as the wallpaper (to compare the glass over a busy picture)
    readonly property string fakeWall: app.testMode ? Quickshell.env("ISHELL_LOCK_FAKEWALL") : ""
    readonly property string wallFile: fakeWall !== "" ? fakeWall : (app.wallpaper.indexOf("/") === 0 ? app.wallpaper : publishedWall)

    // The lock comes down from the top like the iPhone's, except when it shows up right after a boot (uptime under 3 min, or
    // ISHELL_LOCK_BOOT=1 from the autostart): then it just appears. `entered` flips on a timer so the Behavior sees the change.
    property bool entered: false
    property bool bootLock: Quickshell.env("ISHELL_LOCK_BOOT") === "1"
    FileView { path: "/proc/uptime"; onLoaded: { const u = parseFloat(text()); if (!isNaN(u) && u < 180) ui.bootLock = true; } }
    // Lock and unlock timings are measured at 60 fps from an iPhone screen recording (no music, an app open):
    //   lock    t=0     the app dims to 77 % in ~0.12 s while the sheet peeks in from the top and creeps down (bottom edge 0 -> 44 % in 0.2 s),
    //           t=0.2   then it falls fast (44 -> 78 % in 0.07 s) and brakes over ~0.45 s (OutQuart). The sheet is translucent while it moves.
    //   unlock  t=0     the sheet leaves fast and brakes (50 % of the change in ~0.08 s, 90 % in ~0.2 s; OutCubic, 380 ms) and turns translucent (~50 %),
    //           showing the app, which brightens back to full in ~0.2 s. No black screen: the app is simply there when the sheet is gone.
    property real sheetFrac: 1          // 1 = the sheet is fully above the screen, 0 = in place
    property real sheetAlpha: 0.4
    property real deskDim: 0
    SequentialAnimation {
        id: enterAnim
        ParallelAnimation {
            NumberAnimation { target: ui; property: "sheetFrac"; to: 0.56; duration: 200; easing.type: Easing.Linear }
            NumberAnimation { target: ui; property: "deskDim"; to: 0.25; duration: 120; easing.type: Easing.OutQuad }
            NumberAnimation { target: ui; property: "sheetAlpha"; to: 1; duration: 250 }
        }
        NumberAnimation { target: ui; property: "sheetFrac"; to: 0; duration: 450; easing.type: Easing.OutQuart }
    }
    ParallelAnimation {
        id: exitAnim
        NumberAnimation { target: ui; property: "sheetFrac"; to: 1; duration: 380; easing.type: Easing.OutCubic }
        NumberAnimation { target: ui; property: "sheetAlpha"; to: 0.5; duration: 150 }
        NumberAnimation { target: ui; property: "deskDim"; to: 0; duration: 230; easing.type: Easing.OutQuad }
    }
    Connections { target: ui.app; function onUnlockingChanged() { if (ui.app.unlocking) { enterAnim.stop(); exitAnim.start(); } } }
    Timer {
        running: true; interval: 90
        onTriggered: {
            ui.entered = true;
            if (ui.bootLock) { ui.sheetFrac = 0; ui.sheetAlpha = 1; ui.deskDim = 0.25; }   // right after a boot it just appears
            else enterAnim.start();
        }
    }
    focus: true
    Component.onCompleted: {
        forceActiveFocus();
        if (app.face === "scan") islandOn = true;
        app.unlockDelay = 390;      // the sheet leaves in 380 ms and the lock closes right then: any wait after that showed ~0.2 s of black in the test (the compositor left the desktop undrawn while the lock windows lingered)
    }
    // test mode demo (no input needed): ISHELL_LOCK_DEMO=1 ishell lock --test plays the unlock after 3.5 s
    Timer { running: app.testMode && Quickshell.env("ISHELL_LOCK_DEMO") === "1"; interval: 3500; onTriggered: { app.state = "ok"; app.finishUnlock(); } }

    // ---- input: type the password, Enter submits (same keys as the iPhone style)
    Keys.onPressed: event => {
        // test mode only (ishell lock --test is not a real lock): Ctrl+Enter plays the unlock animation without a password
        if (app.testMode && (event.modifiers & Qt.ControlModifier) && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
            app.state = "ok"; app.finishUnlock(); event.accepted = true; return;
        }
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
        }
        event.accepted = true;
    }
    MouseArea { anchors.fill: parent; onClicked: ui.forceActiveFocus() }

    // ---- the desktop as it was (what the lock slides away from). Like the iPhone (measured from a 60 fps screen recording):
    // while the lock comes down the home dims; on unlock the home shows zoomed in and blurred and settles to 1.0 in ~0.45 s.
    Rectangle { anchors.fill: parent; color: "black" }
    // The desktop as it was dims while the lock is down (the iPhone does the same to the app behind it) and brightens back as the sheet leaves.
    Item {
        id: desk
        anchors.fill: parent
        Image {
            anchors.fill: parent
            source: ui.screenName !== "" ? "file://" + app.runDir + "/" + ui.screenName + ".png" : ""
            fillMode: Image.PreserveAspectCrop
            cache: false
        }
        Rectangle { anchors.fill: parent; color: "black"; opacity: ui.deskDim }
    }

    // rounded bottom corners of the sheet (visible while it slides, like the phone's)
    Item {
        id: sheetMask
        width: ui.width; height: ui.height
        layer.enabled: true; visible: false
        Rectangle { anchors.fill: parent; color: "black"; topLeftRadius: 0; topRightRadius: 0; bottomLeftRadius: 56 * ui.s; bottomRightRadius: 56 * ui.s }
    }
    Item {
        id: view
        width: parent.width; height: parent.height
        y: -ui.sheetFrac * height
        opacity: ui.sheetAlpha
        visible: ui.sheetFrac < 0.999                       // once it has left, it is not drawn at all
        layer.enabled: ui.sheetFrac > 0.001 || ui.sheetAlpha < 0.99
        layer.effect: MultiEffect { maskEnabled: true; maskSource: sheetMask }

        Rectangle { anchors.fill: parent; color: "#101418" }
        Image {
            id: wall
            anchors.fill: parent
            source: ui.wallFile !== "" ? "file://" + ui.wallFile : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }

        // ---- status icons, top right (Wi-Fi, battery)
        SystemClock { id: clk; precision: SystemClock.Minutes }
        readonly property var bat: UPower.displayDevice
        readonly property bool hasBat: bat && bat.isLaptopBattery
        readonly property int batPct: hasBat ? Math.round(bat.percentage * 100) : 0
        Row {
            x: parent.width - width - 16 * ui.s; y: 15 * ui.s - height / 2
            spacing: 12 * ui.s
            Image { visible: view.hasBat; anchors.verticalCenter: parent.verticalCenter; width: 24 * ui.s; height: 14 * ui.s; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(96, 56)
                    source: "file://" + Quickshell.shellPath("../assets/sf/bar-battery-" + (view.batPct > 87 ? 100 : view.batPct > 62 ? 75 : view.batPct > 37 ? 50 : view.batPct > 12 ? 25 : 0) + ".svg") }
            Image { anchors.verticalCenter: parent.verticalCenter; width: 16 * ui.s; height: 16 * ui.s; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(48, 48)
                    source: "file://" + Quickshell.shellPath("../assets/sf/wifi.svg") }
        }

        // ---- date and glass clock
        Text {
            id: dateText
            anchors.horizontalCenter: parent.horizontalCenter
            y: 119 * ui.s - height / 2
            text: Qt.locale("en_US").toString(ui.shownDate, "ddd MMM d")
            color: "white"
            font.family: ui.fontSerif; font.pixelSize: 30 * ui.s; font.weight: Font.DemiBold
            layer.enabled: true
            layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "#55000000"; shadowBlur: 0.6; shadowVerticalOffset: 1 }
        }
        // the wallpaper as a texture, shared by the glass clock and the music card (re-read once the picture is ready and when music starts)
        ShaderEffectSource { id: wallTex; sourceItem: wall; hideSource: false; live: false; visible: false }
        Connections { target: wall; function onStatusChanged() { if (wall.status === Image.Ready) wallTex.scheduleUpdate(); } }
        Item {
            id: clock
            anchors.horizontalCenter: parent.horizontalCenter
            width: 460 * ui.s; height: 210 * ui.s
            y: 207 * ui.s - height / 2
            readonly property string txt: (ui.shownDate.getHours() % 12 || 12) + ":" + ("0" + ui.shownDate.getMinutes()).slice(-2)
            Item {
                id: clockText
                anchors.fill: parent
                visible: false
                Text {
                    anchors.centerIn: parent
                    text: clock.txt
                    font.family: ui.fontSerifBlack; font.pixelSize: 168 * ui.s; font.weight: Font.Black
                    color: "white"
                }
            }
            ShaderEffectSource { id: clockMask; sourceItem: clockText; hideSource: true; live: true; visible: false }
            // soft shadow under the glass digits
            MultiEffect { anchors.fill: parent; source: clockMask; colorization: 1.0; colorizationColor: "black"; opacity: 0.30
                          blurEnabled: true; blur: 0.5; blurMax: 24; y: 4 * ui.s; visible: clockMask.sourceItem !== null }
            // glass: the Astrax Liquid Glass v5 (hyprglass ARCHI mode, as the card) on the digits: archi-glyph.frag, widget preset
            ShaderEffect {
                anchors.fill: parent
                property var src: wallTex
                property var maskTex: clockMask
                property real bezel: 18 * ui.s
                property real ior: 3.0
                property real chroma: 0.25
                property real spec: 0.25
                property real tintA: 0.0118
                property real bodyA: 0.92
                property real blurPx: 0.6 * ui.s
                property vector2d size: Qt.vector2d(width, height)
                property vector2d origin: Qt.vector2d(clock.x, clock.y)
                property vector2d screen: Qt.vector2d(view.width, view.height)
                fragmentShader: Qt.resolvedUrl("archi-glyph.frag.qsb")
            }
        }

        // ---- widgets row: battery
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 314 * ui.s - height / 2
            spacing: 28 * ui.s
            visible: view.hasBat || app.dnd
            Row {
                visible: view.hasBat; spacing: 5 * ui.s; anchors.verticalCenter: parent.verticalCenter
                Text { text: ""; color: "white"; font.family: "Iosevka Nerd Font"; font.pixelSize: 15 * ui.s; anchors.verticalCenter: parent.verticalCenter }
                Text { text: view.batPct + "%"; color: "white"; font.family: ui.fontText; font.pixelSize: 17 * ui.s; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            }
            Row {
                visible: app.dnd; spacing: 5 * ui.s; anchors.verticalCenter: parent.verticalCenter
                Image { width: 15 * ui.s; height: 15 * ui.s; anchors.verticalCenter: parent.verticalCenter; sourceSize: Qt.size(48, 48)
                        source: "file://" + Quickshell.shellPath("../assets/sf/moon.fill.svg") }
                Text { text: "Focus"; color: "white"; font.family: ui.fontText; font.pixelSize: 17 * ui.s; font.weight: Font.Medium; anchors.verticalCenter: parent.verticalCenter }
            }
        }

        // ---- music: Canopy's "art expand" look (measured from the official video hl-art.mp4, 1920 x 1242 = 1728 x 1117 pt):
        // the art 471 pt square at y=326 and a compact glass card (no thumbnail) 329 x 139 pt at y=839. The clock and date keep their
        // places. The art grows out of the card's corner when music starts. (Canopy also blows the art up as the wallpaper: another phase.)
        // the art: from the card's corner (60 pt) to the big square (471 pt) when music starts
        Item {
            id: bigArt
            property real p: ui.music && ui.bigArtOn ? 1 : 0
            Behavior on p { NumberAnimation { duration: 560; easing.type: Easing.OutCubic } }
            readonly property real sx: card.x + 19 * ui.s
            readonly property real sy: card.y + 19 * ui.s
            readonly property real bx: (view.width - 471 * ui.s) / 2
            readonly property real by: 326 * ui.s
            visible: p > 0.01
            x: sx + (bx - sx) * p; y: sy + (by - sy) * p
            width: (60 + (471 - 60) * p) * ui.s; height: width
            opacity: Math.min(1, p * 3)
            Rectangle {
                anchors.fill: parent; anchors.topMargin: 6 * ui.s; radius: artMask.radius; color: "black"; opacity: 0.38 * parent.p
                layer.enabled: true
                layer.effect: MultiEffect { blurEnabled: true; blur: 0.7; blurMax: 28 }
            }
            Image { id: artImg; anchors.fill: parent; visible: false; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false; source: ui.artLocal; sourceSize: Qt.size(960, 960); layer.enabled: true; layer.smooth: true; layer.mipmap: true }
            Rectangle { id: artMask; anchors.fill: parent; radius: (14 - 4 * parent.p) * ui.s; antialiasing: true; layer.enabled: true; layer.smooth: true; layer.mipmap: true; visible: false }
            Rectangle { anchors.fill: parent; radius: artMask.radius; color: Qt.rgba(1, 1, 1, 0.12); visible: artImg.status !== Image.Ready }
            MultiEffect { anchors.fill: parent; source: artImg; maskEnabled: true; maskSource: artMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0; visible: artImg.status === Image.Ready }
        }

        // compact glass card, 329 x 139
        Item {
            id: card
            visible: opacity > 0.01
            opacity: ui.music ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 320 } }
            width: 329 * ui.s; height: (ui.bigArtOn ? 139 : 177) * ui.s
            x: (parent.width - width) / 2; y: (ui.bigArtOn ? 839 : 701) * ui.s
            // the Astrax Liquid Glass v5 (hyprglass v5, ARCHI mode: the glass of the widgets) ported to a shader (archi-glass.frag) with the
            // widget preset: 30 px bezel, 0.6 px blur, specular 0.25, tint #FFFFFF03. The Astrax rice draws it in the compositor on layer windows,
            // which a session lock cannot show, so the lock draws the same algorithm itself.
            Timer { running: ui.music; interval: 900; onTriggered: wallTex.scheduleUpdate() }
            ShaderEffect {
                id: cardGlass
                anchors.fill: parent
                visible: !ui.frostGlass
                property variant src: wallTex
                property real radius: 30 * ui.s
                property real bezel: 30 * ui.s
                property real ior: 3.0
                property real chroma: 0.25
                property real spec: 0.25
                property real tintA: 0.0118
                property real blurPx: 0.6 * ui.s
                property vector2d size: Qt.vector2d(width, height)
                property vector2d origin: Qt.vector2d(card.x, card.y)
                property vector2d screen: Qt.vector2d(view.width, view.height)
                fragmentShader: Qt.resolvedUrl("archi-glass.frag.qsb")
            }
            // the other glass: the one iShell's right-click menus and the Dock use (GlassPanel / Dock "frost"): the backdrop blurred wide and clipped
            // to the rounded rectangle (frost.frag), a tint over it and a thin outline. Plugin option "cardGlass".
            ShaderEffect {
                anchors.fill: parent
                visible: ui.frostGlass
                property variant src: wallTex
                property real radius: 30 * ui.s
                property real strength: 0.6
                property real band: Math.min(radius, 14 + strength * 20)
                property vector2d stretch: Qt.vector2d(1, 1)
                property vector2d size: Qt.vector2d(width, height)
                property vector2d origin: Qt.vector2d(card.x, card.y)
                property vector2d screen: Qt.vector2d(view.width, view.height)
                fragmentShader: Qt.resolvedUrl("frost.frag.qsb")
            }
            Rectangle {   // the Dock's frost tint (dark variant)
                visible: ui.frostGlass
                anchors.fill: parent; anchors.margins: 1; radius: 29 * ui.s; antialiasing: true
                color: Qt.rgba(0.06, 0.06, 0.07, 0.34)
            }
            Rectangle {   // the thin outline (Theme.glassEdge, dark)
                visible: ui.frostGlass
                anchors.fill: parent; radius: 30 * ui.s; antialiasing: true; color: "transparent"
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.34)
            }
            // thumbnail (thumbnail layout only)
            Item {
                visible: !ui.bigArtOn
                x: 19 * ui.s; y: 19 * ui.s; width: 60 * ui.s; height: width
                Image { id: thumbImg; anchors.fill: parent; visible: false; fillMode: Image.PreserveAspectCrop; asynchronous: true; cache: false; source: ui.artLocal; sourceSize: Qt.size(240, 240); layer.enabled: true; layer.smooth: true; layer.mipmap: true }
                Rectangle { id: thumbMask; anchors.fill: parent; radius: 14 * ui.s; antialiasing: true; layer.enabled: true; layer.smooth: true; layer.mipmap: true; visible: false }
                Rectangle { anchors.fill: parent; radius: thumbMask.radius; color: Qt.rgba(1, 1, 1, 0.12); visible: thumbImg.status !== Image.Ready }
                MultiEffect { anchors.fill: parent; source: thumbImg; maskEnabled: true; maskSource: thumbMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1.0; visible: thumbImg.status === Image.Ready }
            }
            Column {
                x: ui.bigArtOn ? 20 * ui.s : 99 * ui.s; y: (ui.bigArtOn ? 17 : 41) * ui.s; width: parent.width - x - 20 * ui.s; spacing: 1 * ui.s
                Text { width: parent.width; horizontalAlignment: ui.bigArtOn ? Text.AlignHCenter : Text.AlignLeft; elide: Text.ElideRight; text: ui.player ? ui.player.trackTitle : ""; color: "white"; font.family: ui.fontText; font.pixelSize: (ui.bigArtOn ? 13 : 15) * ui.s; font.weight: Font.DemiBold }
                Text { width: parent.width; horizontalAlignment: ui.bigArtOn ? Text.AlignHCenter : Text.AlignLeft; elide: Text.ElideRight; text: ui.player ? ui.player.trackArtist : ""; color: Qt.rgba(1, 1, 1, 0.62); font.family: ui.fontText; font.pixelSize: (ui.bigArtOn ? 12 : 14) * ui.s }
            }
            // equalizer bars
            Row {
                id: eqRow
                x: (ui.bigArtOn ? 283 : 281) * ui.s; y: (ui.bigArtOn ? 29 : 43) * ui.s - height / 2; spacing: 2 * ui.s
                property real t: 0
                FrameAnimation { running: ui.player !== null && ui.player.isPlaying && ui.music; onTriggered: eqRow.t += frameTime }
                Repeater {
                    model: 5
                    Rectangle {
                        required property int index
                        width: 1.6 * ui.s; radius: width / 2; anchors.verticalCenter: parent.verticalCenter
                        height: Math.max(2 * ui.s, 11 * ui.s * (0.3 + 0.7 * Math.abs(Math.sin(eqRow.t * (2.4 + index * 0.9) + index * 1.7))))
                        color: Qt.rgba(1, 1, 1, 0.6)
                    }
                }
            }
            // elapsed, bar, remaining
            Text { x: 29 * ui.s; y: (ui.bigArtOn ? 66 : 95.5) * ui.s - height / 2; text: ui.player ? ui.mmss(ui.player.position) : "0:00"; color: Qt.rgba(1, 1, 1, 0.62); font.family: ui.fontText; font.pixelSize: 10 * ui.s; font.weight: Font.Medium }
            Rectangle {
                x: 56 * ui.s; y: (ui.bigArtOn ? 66 : 95.5) * ui.s - height / 2; width: 214 * ui.s; height: 4 * ui.s; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.26)
                Rectangle { width: ui.player && ui.player.length > 0 ? parent.width * Math.min(1, ui.player.position / ui.player.length) : 0; height: parent.height; radius: height / 2; color: Qt.rgba(1, 1, 1, 0.8) }
            }
            Text { x: 300 * ui.s - width; y: (ui.bigArtOn ? 66 : 95.5) * ui.s - height / 2; text: ui.player && ui.player.length > 0 ? "-" + ui.mmss(ui.player.length - ui.player.position) : ""; color: Qt.rgba(1, 1, 1, 0.62); font.family: ui.fontText; font.pixelSize: 10 * ui.s; font.weight: Font.Medium }
            // controls
            Repeater {
                model: [{ cx: 103, w: 22, h: 14, a: "prev" }, { cx: 166, w: 20, h: 24, a: "toggle" }, { cx: 229, w: 22, h: 14, a: "next" }]
                delegate: Item {
                    required property var modelData
                    x: (modelData.cx - modelData.w / 2) * ui.s; y: ((ui.bigArtOn ? 104.5 : 137) - modelData.h / 2) * ui.s
                    width: modelData.w * ui.s; height: modelData.h * ui.s
                    Image { anchors.fill: parent; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(96, 96); mipmap: true
                            source: "file://" + Quickshell.shellPath("../assets/sf/" + (modelData.a === "toggle" ? (ui.player && ui.player.isPlaying ? "pause.fill" : "play.fill") : modelData.a === "next" ? "forward.fill" : "backward.fill") + ".svg") }
                    MouseArea { anchors { fill: parent; margins: -10 } onClicked: { if (!ui.player) return; if (modelData.a === "toggle") ui.player.togglePlaying(); else if (modelData.a === "next") ui.player.next(); else ui.player.previous(); } }
                }
            }
            // the real SF Symbol airpods.max (assets/sf, from the SF Symbols set)
            Image {
                x: 292 * ui.s - width / 2; y: (ui.bigArtOn ? 104.5 : 137) * ui.s - height / 2
                height: 20 * ui.s; width: height * 1.0; fillMode: Image.PreserveAspectFit; sourceSize: Qt.size(96, 96); mipmap: true; opacity: 0.5
                source: "file://" + Quickshell.shellPath("../assets/sf/airpods.max.svg")
            }
        }

        // ---- password pill + help + caption
        Item {
            id: pw
            property real shake: 0
            SequentialAnimation {
                running: ui.failed
                NumberAnimation { target: pw; property: "shake"; to: -9 * ui.s; duration: 50 }
                NumberAnimation { target: pw; property: "shake"; to: 9 * ui.s; duration: 70 }
                NumberAnimation { target: pw; property: "shake"; to: -6 * ui.s; duration: 60 }
                NumberAnimation { target: pw; property: "shake"; to: 0; duration: 60 }
            }
            Rectangle {
                id: pill
                width: 158 * ui.s; height: 26 * ui.s; radius: height / 2
                x: (view.width - width) / 2 + pw.shake; y: 1003 * ui.s
                color: Qt.rgba(1, 1, 1, 0.22); border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.18)
                clip: true
                Text {
                    visible: app.password.length === 0
                    anchors { left: parent.left; leftMargin: 14 * ui.s; verticalCenter: parent.verticalCenter }
                    text: "Enter Password"; color: Qt.rgba(1, 1, 1, 0.62); font.family: ui.fontText; font.pixelSize: 12 * ui.s; font.weight: Font.Medium
                }
                Text {
                    visible: app.password.length > 0
                    anchors { left: parent.left; leftMargin: 12 * ui.s; verticalCenter: parent.verticalCenter }
                    text: "•".repeat(Math.min(app.password.length, 22)); color: "white"; font.family: ui.fontText; font.pixelSize: 12 * ui.s; font.letterSpacing: 2 * ui.s
                }
                Rectangle {   // caret
                    visible: app.password.length === 0 && !ui.busy
                    x: 9 * ui.s; anchors.verticalCenter: parent.verticalCenter; width: 1; height: 14 * ui.s; color: "white"
                    SequentialAnimation on opacity { loops: Animation.Infinite; NumberAnimation { to: 0; duration: 520 } NumberAnimation { to: 1; duration: 520 } }
                }
            }
            Rectangle {
                width: 18 * ui.s; height: width; radius: width / 2; color: "transparent"; border.width: 1.4; border.color: Qt.rgba(1, 1, 1, 0.85)
                x: pill.x + pill.width + 11 * ui.s; y: pill.y + (pill.height - height) / 2
                Text { anchors.centerIn: parent; text: "?"; color: Qt.rgba(1, 1, 1, 0.9); font.family: ui.fontText; font.pixelSize: 11 * ui.s; font.weight: Font.DemiBold }
            }
            Text {
                x: (view.width - width) / 2 + pw.shake
                y: 1045 * ui.s - height / 2
                text: ui.failed ? "Incorrect password" : ui.busy ? "Verifying…" : app.face === "scan" ? "Face ID or Enter Password" : "Enter Password"
                color: "white"; font.family: ui.fontText; font.pixelSize: 12 * ui.s; font.weight: Font.Medium
            }
        }
    }

    // ---- Face ID card at the top: a black rounded square with the glyph, the same scan / unlocked / fail states as the iPhone lock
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
        id: faceCard
        z: 20
        anchors.horizontalCenter: parent.horizontalCenter
        y: 3 * ui.s
        width: 87 * ui.s; height: width; radius: 27 * ui.s
        color: "black"
        opacity: ui.islandOn ? 1 : 0
        scale: ui.islandOn ? 1 : 0.7
        transformOrigin: Item.Top
        visible: opacity > 0.01
        Behavior on opacity { NumberAnimation { duration: 180 } }
        Behavior on scale { NumberAnimation { duration: 260; easing.type: Easing.OutBack; easing.overshoot: 0.8 } }
        FaceGlyph {
            anchors.centerIn: parent
            scale: faceCard.width / 150
            opacity: ui.islandOn ? 1 : 0
            phase: ui.app.face === "scan" ? "glyph" : ui.app.face === "ok" ? "unlocked" : ui.app.face === "fail" ? "fail" : "none"
        }
    }
}
