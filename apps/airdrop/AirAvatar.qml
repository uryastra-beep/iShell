import QtQuick
import "Fmt.js" as Fmt

// Finder AirDrop avatar: grey disc with the white contact silhouette (phones, tablets), or a dark disc with the
// initial (computers, web clients). `progress` (0..1, or -1 for none) draws the blue transfer ring around it.
Item {
    id: a
    property var device: ({})
    property real size: 40
    property real progress: -1
    property color tint: "transparent"       // pastel disc (the radar); transparent = the grey Finder disc
    property string photoUrl: ""             // custom picture (file:// url); empty = the default silhouette
    readonly property bool tinted: tint.a > 0
    readonly property string kind: Fmt.deviceKind(device)
    readonly property bool person: kind === "phone" || kind === "tablet"
    readonly property string letter: ((device.alias || "?").trim().charAt(0) || "?").toUpperCase()
    width: size; height: size

    Canvas {
        id: disc
        anchors.fill: parent
        antialiasing: true
        onPaint: {
            const ctx = getContext("2d"), s = width;
            ctx.reset();
            ctx.beginPath(); ctx.arc(s / 2, s / 2, s / 2, 0, Math.PI * 2); ctx.closePath(); ctx.clip();
            const g = ctx.createLinearGradient(0, 0, 0, s);
            g.addColorStop(0, a.tinted ? Qt.lighter(a.tint, 1.12) : (a.person ? "#a8abb7" : "#666667"));
            g.addColorStop(1, a.tinted ? a.tint : (a.person ? "#9fa3ae" : "#4d4d4e"));
            ctx.fillStyle = g; ctx.fillRect(0, 0, s, s);
            if (a.person) {
                const k = s / 100;
                ctx.fillStyle = a.tinted ? Qt.darker(a.tint, 1.45) : "#fffeff";
                ctx.beginPath(); ctx.arc(50 * k, 39 * k, 17.5 * k, 0, Math.PI * 2); ctx.fill();
                ctx.beginPath(); ctx.moveTo(19 * k, 101 * k); ctx.bezierCurveTo(19 * k, 76 * k, 33 * k, 68 * k, 50 * k, 68 * k);
                ctx.bezierCurveTo(67 * k, 68 * k, 81 * k, 76 * k, 81 * k, 101 * k); ctx.closePath(); ctx.fill();
            }
        }
        Connections { target: a; function onTintChanged() { disc.requestPaint(); } function onPersonChanged() { disc.requestPaint(); } function onSizeChanged() { disc.requestPaint(); } }
    }
    Text {
        visible: !a.person
        anchors.centerIn: parent
        text: a.letter; color: a.tinted ? Qt.darker(a.tint, 1.6) : "#ffffff"
        font.family: AirStyle.font; font.pixelSize: a.size * 0.5; font.weight: Font.Medium
    }
    Canvas {
        id: ring
        visible: a.progress >= 0
        x: -5; y: -5; width: a.size + 10; height: a.size + 10
        antialiasing: true
        onPaint: {
            const ctx = getContext("2d"); ctx.reset();
            ctx.strokeStyle = "#7f8df5"; ctx.lineWidth = 2.5; ctx.lineCap = "round";
            ctx.beginPath(); ctx.arc(width / 2, height / 2, a.size / 2 + 3, -Math.PI / 2, -Math.PI / 2 + Math.PI * 2 * Math.max(0.001, a.progress)); ctx.stroke();
        }
        Connections { target: a; function onProgressChanged() { ring.requestPaint(); } }
    }
    Canvas {   // custom photo, cropped to the disc (Canvas clip: works on any backend, no shader effects)
        id: pic
        anchors.fill: parent
        antialiasing: true
        property bool ready: false
        visible: ready
        onPaint: {
            const ctx = getContext("2d"); ctx.reset();
            if (!isImageLoaded(a.photoUrl)) return;
            ctx.beginPath(); ctx.arc(width / 2, height / 2, width / 2, 0, Math.PI * 2); ctx.closePath(); ctx.clip();
            ctx.drawImage(a.photoUrl, 0, 0, width, height);
        }
        // Canvas only emits imageLoaded for a fresh load: a url it already has cached (the device left and came back) never fires it,
        // so also poll until isImageLoaded is true.
        function load() {
            if (a.photoUrl === "") { ready = false; return; }   // a new ?v= keeps showing the old picture until the new one is ready
            loadImage(a.photoUrl);
            if (isImageLoaded(a.photoUrl)) { ready = true; requestPaint(); return; }   // already cached: no grey frame in between
            wait.n = 0; wait.restart();
        }
        onImageLoaded: { ready = a.photoUrl !== "" && isImageLoaded(a.photoUrl); requestPaint(); }
        Component.onCompleted: load()
        Connections { target: a; function onPhotoUrlChanged() { pic.load(); } }
        Timer {
            id: wait
            property int n: 0
            interval: 60; repeat: true
            onTriggered: { if (a.photoUrl !== "" && pic.isImageLoaded(a.photoUrl)) { pic.ready = true; pic.requestPaint(); stop(); } else if (++n > 50) stop(); }
        }
    }
}
