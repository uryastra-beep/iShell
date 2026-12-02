import QtQuick
import QtQuick.Shapes

// The clock widget of Astrax (ClockFaceIOS): tall glass numerals drawn as round strokes, with its Liquid Glass shader
// (glass-glyph-lg.frag, the Astrax one). Ported to the lock: the glass refracts the lock's own wallpaper (`backdrop`).
// Always 12 h, no leading zero, like the iPhone lock screen.
Item {
    id: root

    property date now: new Date()
    property Item backdrop: null            // the lock wallpaper item (the glass refracts it)
    readonly property bool showDate: false

    readonly property string hourStr: String((now.getHours() % 12) || 12)
    readonly property string minuteStr: Qt.formatDateTime(now, "mm")
    readonly property var chars: (hourStr + ":" + minuteStr).split("")
    readonly property int digitCount: chars.length - 1

    readonly property real areaTop: height * 0.03
    readonly property real areaWidth: width * 0.94
    readonly property real areaHeight: Math.max(1, height - areaTop - height * 0.03)
    readonly property real gapRatio: 0.12
    readonly property real colonRatio: 0.4
    readonly property real cw: Math.max(1, Math.min(areaHeight * 0.34,
        areaWidth / (digitCount + colonRatio + (digitCount + 1) * gapRatio)))
    readonly property real gap: cw * gapRatio
    readonly property real colonW: cw * colonRatio
    readonly property real contentWidth: cw * (digitCount + colonRatio) + gap * digitCount
    readonly property real stroke: cw * 0.26

    function roundRect(x0, y0, x1, y1, r) {
        return "M" + (x0 + r) + " " + y0
            + " H" + (x1 - r) + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (y0 + r)
            + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 1 " + (x1 - r) + " " + y1
            + " H" + (x0 + r) + " A" + r + " " + r + " 0 0 1 " + x0 + " " + (y1 - r)
            + " V" + (y0 + r) + " A" + r + " " + r + " 0 0 1 " + (x0 + r) + " " + y0 + " Z";
    }

    function glyphPath(ch, w, h, s) {
        let x0 = s / 2, x1 = w - s / 2, y0 = s / 2, y1 = h - s / 2;
        let ym = h / 2, r = (x1 - x0) / 2;
        switch (ch) {
        case "0":
            return roundRect(x0, y0, x1, y1, r);
        case "1":
            return "M" + x0 + " " + (y0 + r) + " L" + x1 + " " + y0 + " V" + y1;
        case "2": {
            let d = (y1 - y0 - r) * 0.45;
            return "M" + x0 + " " + (y0 + r) + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (y0 + r)
                + " C" + x1 + " " + (y0 + r + d) + " " + x0 + " " + (y1 - d) + " " + x0 + " " + y1
                + " H" + x1;
        }
        case "3":
            return "M" + x0 + " " + (y0 + r) + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (y0 + r)
                + " V" + (ym - r) + " A" + r + " " + r + " 0 0 1 " + (x1 - r) + " " + ym
                + " H" + (x0 + r * 0.3)
                + " M" + (x1 - r) + " " + ym + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (ym + r)
                + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 1 " + x0 + " " + (y1 - r);
        case "4": {
            let xs = x0 + (x1 - x0) * 0.68, yb = y0 + (y1 - y0) * 0.7;
            return "M" + xs + " " + y1 + " V" + y0 + " L" + x0 + " " + yb + " H" + x1;
        }
        case "5": {
            let yq = ym + 0.04 * h;
            return "M" + x1 + " " + y0 + " H" + x0 + " V" + yq + " H" + (x1 - r)
                + " A" + r + " " + r + " 0 0 1 " + x1 + " " + (yq + r)
                + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 1 " + (x1 - r) + " " + y1 + " H" + x0;
        }
        case "6":
        case "9": {
            let yq = ym + 0.04 * h;
            return "M" + x1 + " " + y0 + " H" + (x0 + r)
                + " A" + r + " " + r + " 0 0 0 " + x0 + " " + (y0 + r)
                + " V" + (y1 - r) + " A" + r + " " + r + " 0 0 0 " + (x0 + r) + " " + y1
                + " H" + (x1 - r) + " A" + r + " " + r + " 0 0 0 " + x1 + " " + (y1 - r)
                + " V" + (yq + r) + " A" + r + " " + r + " 0 0 0 " + (x1 - r) + " " + yq
                + " H" + x0;
        }
        case "7":
            return "M" + x0 + " " + y0 + " H" + x1 + " L" + (x0 + (x1 - x0) * 0.3) + " " + y1;
        case "8":
            return roundRect(x0, y0, x1, ym, r) + " " + roundRect(x0, ym, x1, y1, r);
        }
        return "";
    }

    // un caracter dibujado (digito de trazo, o los dos puntos)
    component GlyphShape: Item {
        id: gs
        property string ch: ""
        property real strokeW: root.stroke
        property color col: "white"
        readonly property bool isColon: ch === ":"

        Shape {
            anchors.fill: parent
            visible: !gs.isColon && gs.ch !== ""
            rotation: gs.ch === "9" ? 180 : 0
            preferredRendererType: Shape.CurveRenderer

            ShapePath {
                strokeWidth: gs.strokeW
                strokeColor: gs.col
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                joinStyle: ShapePath.RoundJoin
                PathSvg {
                    path: root.glyphPath(gs.ch, gs.width, gs.height, root.stroke)
                }
            }
        }

        Repeater {
            model: gs.isColon ? 2 : 0

            Rectangle {
                required property int index
                width: Math.max(1, root.stroke * 1.1 - (root.stroke - gs.strokeW))
                height: width
                radius: width / 2
                color: gs.col
                x: (gs.width - width) / 2
                y: gs.height * (index === 0 ? 0.35 : 0.65) - height / 2
            }
        }
    }

    // fila de caracteres; cada posicion es persistente y solo hace fade
    // (viejo -> nuevo) cuando SU caracter cambia
    component Glyphs: Row {
        id: glyphs
        property real strokeW: root.stroke
        property color col: "white"
        spacing: root.gap

        Repeater {
            model: root.chars.length

            Item {
                id: cell
                required property int index
                readonly property string ch: root.chars[index] !== undefined ? root.chars[index] : ""
                readonly property bool isColon: ch === ":"
                property string curCh: ch
                property string prevCh: ""
                property real fadeT: 1

                width: isColon ? root.colonW : root.cw
                height: root.areaHeight

                // El viejo se va casi de golpe (~50 ms); el nuevo se revela de abajo hacia arriba con un
                // degradado muy suave (~0.7 s), como el cambio de hora del iPhone (medido de una grabacion al 50 %).
                property real oldAlpha: 1
                NumberAnimation { id: oldOut; target: cell; property: "oldAlpha"; from: 1; to: 0; duration: 60; easing.type: Easing.OutQuad }
                NumberAnimation {
                    id: fadeAnim
                    target: cell
                    property: "fadeT"
                    from: 0
                    to: 1
                    duration: 700
                    easing.type: Easing.InOutSine
                    onFinished: cell.prevCh = ""
                }
                onChChanged: {
                    if (ch === curCh) return;
                    prevCh = curCh;
                    curCh = ch;
                    oldAlpha = 1;
                    oldOut.restart();
                    fadeAnim.restart();
                }

                GlyphShape {
                    anchors.fill: parent
                    ch: cell.prevCh
                    strokeW: glyphs.strokeW
                    col: glyphs.col
                    opacity: cell.oldAlpha
                    visible: cell.prevCh !== "" && opacity > 0.001
                }
                GlyphShape {
                    anchors.fill: parent
                    ch: cell.curCh
                    strokeW: glyphs.strokeW
                    col: glyphs.col
                    layer.enabled: cell.prevCh !== ""
                    layer.effect: ShaderEffect {
                        property real progress: cell.fadeT
                        property real band: 0.5
                        fragmentShader: Qt.resolvedUrl("reveal.frag.qsb")
                    }
                }
            }
        }
    }

    // ---- glass numerals ----
    Item {
        id: digits
        x: (root.width - root.contentWidth) / 2
        y: root.areaTop
        width: root.contentWidth
        height: root.areaHeight

        // the shapes (opaque) -> mask texture for the shader
        Glyphs { id: maskGlyphs; anchors.fill: parent; col: "white" }
        ShaderEffectSource { id: maskTexture; sourceItem: maskGlyphs; hideSource: true; visible: false; live: true; smooth: true }

        // the lock's wallpaper, as a texture the glass refracts
        ShaderEffectSource {
            id: backdropTexture
            sourceItem: root.backdrop
            hideSource: false
            live: true
            visible: false
        }

        ShaderEffect {
            anchors.fill: parent
            property var src: backdropTexture
            property var maskTex: maskTexture
            property real strength: 0.9
            property real band: Math.max(3, root.stroke * 0.55)
            property real hasBackdrop: root.backdrop ? 1 : 0
            property real vignette: 0.65
            property real outline: 0.9
            property vector2d size: Qt.vector2d(width, height)
            property vector2d origin: root.backdrop ? Qt.vector2d(digits.mapToItem(root.backdrop, 0, 0).x, digits.mapToItem(root.backdrop, 0, 0).y) : Qt.vector2d(0, 0)
            property vector2d screen: root.backdrop ? Qt.vector2d(root.backdrop.width, root.backdrop.height) : Qt.vector2d(1, 1)
            property color tint: "#ffffff"
            fragmentShader: Qt.resolvedUrl("glass-glyph-lg.frag.qsb")
        }
    }
}
