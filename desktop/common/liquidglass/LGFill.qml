import QtQuick
import "material.js" as Material

// Liquid Glass (shayann07/liquidglass, Apache-2.0) over a screen capture, for any panel: give it the capture (`src`, a texture provider), where
// the panel sits on it (`origin`, in the capture's pixels) and the capture's size (`screen`). The capture is an invisible texture provider, so
// it cannot be a ShaderEffectSource's source: crop.frag cuts the part under the panel (plus 2 device px around it) into a layer first.
// Used by iShell's GlassPanel (menus) and by the Dock.
Item {
    id: root
    property var src: null
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screen: Qt.vector2d(1920, 1080)
    property real radius: 20
    property bool dark: true
    property real tintAmount: 50
    property point light: Qt.point(0, -1)      // iOS 27's measured overhead light

    readonly property real dpr: Screen.devicePixelRatio > 0 ? Screen.devicePixelRatio : 1
    readonly property bool active: src !== null && src !== undefined && width > 0 && height > 0

    ShaderEffect {
        id: crop
        x: -2; y: -2; width: root.width + 4; height: root.height + 4
        visible: root.active
        property var src: root.src
        property vector4d rect: Qt.vector4d((root.origin.x - 2) / root.screen.x, (root.origin.y - 2) / root.screen.y,
                                            (root.width + 4) / root.screen.x, (root.height + 4) / root.screen.y)
        fragmentShader: Qt.resolvedUrl("shaders/crop.frag.qsb")
    }
    ShaderEffectSource {
        id: tex
        sourceItem: crop
        hideSource: true
        live: true; visible: false; smooth: true
        textureSize: Qt.size(Math.max(1, Math.ceil((root.width + 4) * root.dpr)), Math.max(1, Math.ceil((root.height + 4) * root.dpr)))
    }
    GlassEffect {
        id: fx
        visible: root.active
        x: -2; y: -2; width: root.width + 4; height: root.height + 4
        source: tex
        field: tex
        uLayerSize: Qt.point(width * root.dpr, height * root.dpr)
    }
    function update() {
        if (width <= 0 || height <= 0 || !fx || typeof fx.setUniforms !== "function") return;   // may be gone before a deferred call runs
        const v = Material.uniforms({ radius: radius, dark: dark, tintAmount: tintAmount, light: [light.x, light.y] }, width * dpr, height * dpr, dpr);
        v.uBase = [1, 1, 1];
        fx.setUniforms(v);
    }
    onWidthChanged: Qt.callLater(update)
    onHeightChanged: Qt.callLater(update)
    onRadiusChanged: Qt.callLater(update)
    onDarkChanged: Qt.callLater(update)
    onDprChanged: Qt.callLater(update)   // el dpr cambia al pasar la ventana a otra pantalla (HDMI 1.0 vs laptop 1.25)
    onTintAmountChanged: Qt.callLater(update)
    Component.onCompleted: update()
}
