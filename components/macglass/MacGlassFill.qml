import QtQuick
import QtQuick.Effects

// MacShell's menu glass (github.com/0-ss/MacShell, MIT, (c) 2026 Rickky), rebuilt for iShell's screen capture. Same recipe as MacShell's
// top-bar menus (MacBar.qml: PopGlassCtx + GGlass + MenuBorder):
//   1. the part of the screen capture around the panel (64 px margin on every side) is blurred (MultiEffect, blurMax 64, 28 px * 1.4)
//   2. that blurred copy (with mipmaps) is the backdrop of MacShell's own liquidglass.frag: squircle bezel + Snell refraction,
//      dispersion, saturation 1.25, tint, specular rim, meniscus, grain
//   3. MenuBorder on top: dark hairline outside + faint wallpaper-coloured edge
// Values are MacShell's menu values: strength 1.25, thickness 22, tint 0.42, rim 0.45 * 0.25, grain 0.015, rimTint 1, no vertical lens.
// Same inputs as components/liquidglass/LGFill.qml (src = capture, origin = panel top-left on it, screen = capture size).
Item {
    id: root
    property var src: null
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screen: Qt.vector2d(1920, 1080)
    property real radius: 12
    property bool dark: true
    property color borderTint: "#8A9AB5"
    property bool border: true

    // MacShell defaults (glassOpacity, glassRim, glassGrain, glassLiquid, topBarBlur)
    property real tint: 0.42
    property real rim: 0.45
    property real grain: 0.015
    property real liquid: 1.0
    property real blur: 28
    property real thickness: 22

    readonly property real m: 64          // capture margin around the panel (PopGlassCtx.m)
    readonly property real pad: 10        // shader item padding around the glass (GGlass.pad)
    readonly property real strength: liquid * 1.25
    readonly property bool active: src !== null && src !== undefined && width > 0 && height > 0

    ShaderEffect {   // cut the part of the screen under the panel (+ margin)
        id: crop
        width: root.width + 2 * root.m; height: root.height + 2 * root.m
        x: -root.m; y: -root.m
        visible: false
        property var src: root.src
        property vector4d rect: Qt.vector4d((root.origin.x - root.m) / root.screen.x, (root.origin.y - root.m) / root.screen.y,
                                            (root.width + 2 * root.m) / root.screen.x, (root.height + 2 * root.m) / root.screen.y)
        fragmentShader: Qt.resolvedUrl("../liquidglass/shaders/crop.frag.qsb")
    }
    ShaderEffectSource {
        id: cropTex
        sourceItem: root.active ? crop : null
        hideSource: true
        live: true; visible: false
    }
    MultiEffect {
        id: blurFx
        source: cropTex
        width: crop.width; height: crop.height
        blurEnabled: true
        blurMax: 64
        blur: Math.min(1.0, root.blur * 1.4 / 64.0)
        autoPaddingEnabled: false
        visible: false
    }
    ShaderEffectSource {
        id: blurTex
        sourceItem: root.active ? blurFx : null
        live: true; visible: false
        mipmap: true
    }

    ShaderEffect {
        visible: root.active
        x: -root.pad; y: -root.pad
        width: root.width + 2 * root.pad
        height: root.height + 2 * root.pad
        fragmentShader: Qt.resolvedUrl("liquidglass.frag.qsb")
        property variant src: blurTex
        property vector2d itemSize: Qt.vector2d(width, height)
        property vector2d glassSize: Qt.vector2d(root.width, root.height)
        property vector2d srcSize: Qt.vector2d(crop.width, crop.height)
        property vector2d srcOffset: Qt.vector2d(root.m - root.pad, root.m - root.pad)
        property real pad: root.pad
        property real radius: root.radius
        property real bezel: Math.min(root.height * 0.36, 26)
        property real thickness: root.thickness * root.strength * 1.6
        property real dispersion: 0.06 * root.strength * 1.3
        property real blurPx: 1.5
        property real tintMix: root.tint * 0.55
        property real saturation: 1.25
        property real dark: root.dark ? 1 : 0
        property real debug: 0
        property real rim: root.rim * 0.25
        property real grain: root.grain * 0.2
        property real magnify: 0                // menus: no vertical lens, the backdrop stays where it really is
        property real shadowAmt: 0
        property real rimTint: 1
        property real ringW: 0
        property real flatInner: 1
    }
    // light mode: a soft frosted-white layer so dark text stays readable (GGlass)
    Rectangle {
        visible: !root.dark && root.active
        anchors.fill: parent; radius: root.radius
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.40) }
            GradientStop { position: 1.0; color: Qt.rgba(0.96, 0.96, 0.98, 0.30) }
        }
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.55)
    }
    MenuBorder {
        visible: root.border && root.active
        z: 2; anchors.fill: parent
        cornerR: root.radius; dark: root.dark; tint: root.borderTint; amount: 1
    }
}
