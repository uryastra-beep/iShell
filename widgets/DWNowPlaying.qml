import QtQuick
import QtQuick.Effects
import Quickshell.Services.Mpris
import "../"

// Now Playing (medium): whatever any player is playing over MPRIS (Spotify, browsers, mpv...): art, progress, play/pause/skip.
// Click the bar to seek where the player allows it.
DWCard {
    id: w
    readonly property var player: {
        const l = Mpris.players.values;
        for (const p of l) if (p.isPlaying) return p;
        return l.length ? l[0] : null;
    }
    FrameAnimation { running: w.player !== null && w.player.isPlaying; onTriggered: w.player.positionChanged() }
    function clock(s) { s = Math.max(0, Math.floor(s)); return Math.floor(s / 60) + ":" + ("0" + (s % 60)).slice(-2); }

    readonly property real art: height - 32
    readonly property real rx: 16 + art + 14
    readonly property real rw: width - 16 - rx

    Rectangle {
        x: 16; y: 16; width: w.art; height: w.art; radius: 10; color: w.fill
        DWText { visible: !(w.player && w.player.trackArtUrl !== ""); anchors.centerIn: parent; text: "♪"; font.pixelSize: 40; color: w.fg2 }
    }
    Image { id: artImg; visible: false; x: 16; y: 16; width: w.art; height: w.art; fillMode: Image.PreserveAspectCrop; asynchronous: true
            source: w.player ? w.player.trackArtUrl : "" }
    Item { id: artMask; x: 16; y: 16; width: w.art; height: w.art; layer.enabled: true; visible: false; Rectangle { anchors.fill: parent; radius: 10 } }
    MultiEffect { x: 16; y: 16; width: w.art; height: w.art; source: artImg; visible: artImg.status === Image.Ready; maskEnabled: true; maskSource: artMask; saturation: w.vib ? -1 : 0 }

    Item {
        visible: w.player === null
        DWText { x: w.rx; y: 30; width: w.rw; text: "Not playing"; kind: "semibold"; font.pixelSize: 15; color: w.fg }
        DWText { x: w.rx; y: 52; width: w.rw; height: 60; wrapMode: Text.Wrap; maximumLineCount: 4; font.pixelSize: 11; color: w.fg2; text: "Play music or a video in any app and it shows up here." }
    }
    Item {
        visible: w.player !== null
        DWText { x: w.rx; y: 15; width: w.rw; text: "NOW PLAYING" + (w.player && w.player.identity ? " · " + w.player.identity.toUpperCase() : ""); kind: "semibold"; font.pixelSize: 11; color: w.fg2 }
        DWText { x: w.rx; y: 30; width: w.rw; text: w.player ? w.player.trackTitle : ""; kind: "semibold"; font.pixelSize: 15; color: w.fg }
        DWText { x: w.rx; y: 50; width: w.rw; text: w.player ? w.player.trackArtist : ""; font.pixelSize: 13; color: w.fg2 }

        Item {
            visible: w.player && w.player.length > 0
            readonly property real frac: w.player && w.player.length > 0 ? Math.min(1, w.player.position / w.player.length) : 0
            Rectangle { x: w.rx; y: 80; width: w.rw; height: 4; radius: 2; color: w.fill }
            Rectangle { visible: parent.frac > 0; x: w.rx; y: 80; width: Math.max(4, w.rw * parent.frac); height: 4; radius: 2; color: w.fg }
            DWText { x: w.rx; y: 88; width: w.rw / 2; text: w.player ? w.clock(w.player.position) : ""; font.pixelSize: 11; color: w.fg2 }
            DWText { x: w.rx + w.rw / 2; y: 88; width: w.rw / 2; horizontalAlignment: Text.AlignRight; text: w.player ? w.clock(w.player.length) : ""; font.pixelSize: 11; color: w.fg2 }
            MouseArea {
                x: w.rx; y: 72; width: w.rw; height: 20
                enabled: w.player && w.player.canSeek
                onClicked: m => { w.player.position = w.player.length * (m.x / width); }
            }
        }
    }

    readonly property real px: (rx + width - 16) / 2
    readonly property real py: height - 16 - 18
    component Skip: Rectangle {
        id: sk
        property bool forward
        property bool on: true
        signal pressed2()
        width: 28; height: 28; radius: 14; color: w.fill
        Canvas { anchors.fill: parent
            property color c: sk.on ? w.fg : w.fg2
            onCChanged: requestPaint()
            onPaint: {
                const g = getContext("2d"), d = sk.forward ? 1 : -1, s = 4.5;
                g.reset(); g.fillStyle = c;
                for (let k = 0; k < 2; k++) { const x = 14 + d * (-4.5 + k * 4.5); g.beginPath(); g.moveTo(x, 14 - s); g.lineTo(x, 14 + s); g.lineTo(x + d * s, 14); g.closePath(); g.fill(); }
            } }
        MouseArea { anchors.fill: parent; enabled: sk.on; cursorShape: Qt.PointingHandCursor; onClicked: sk.pressed2() }
    }
    Skip { x: w.px - 52 - 14; y: w.py - 14; forward: false; on: w.player !== null && w.player.canGoPrevious; onPressed2: w.player.previous() }
    Skip { x: w.px + 52 - 14; y: w.py - 14; forward: true; on: w.player !== null && w.player.canGoNext; onPressed2: w.player.next() }
    Rectangle {
        x: w.px - 18; y: w.py - 18; width: 36; height: 36; radius: 18; color: w.fg
        readonly property color glyph: w.vib ? w.onAccent : w.bg
        Row { visible: w.player !== null && w.player.isPlaying; anchors.centerIn: parent; spacing: 3
            Rectangle { width: 4; height: 13; color: parent.parent.glyph } Rectangle { width: 4; height: 13; color: parent.parent.glyph } }
        Canvas { visible: !(w.player !== null && w.player.isPlaying); anchors.fill: parent
            property color c: parent.glyph
            onCChanged: requestPaint()
            onPaint: { const g = getContext("2d"), t = 7; g.reset(); g.fillStyle = c; g.beginPath(); g.moveTo(18 - t * 0.6, 18 - t); g.lineTo(18 - t * 0.6, 18 + t); g.lineTo(18 + t, 18); g.closePath(); g.fill(); } }
        MouseArea { anchors.fill: parent; enabled: w.player !== null && w.player.canTogglePlaying; cursorShape: Qt.PointingHandCursor; onClicked: w.player.togglePlaying() }
    }
}
