import QtQuick
import "../"
import "liquidglass"
import "macglass"

// A floating Liquid Glass panel for menus and popups. Real glass: the screen behind it is captured
// (PopupLayer) and a shader (shaders/glass-soft-blur.frag, the island's) bends it through the rim with
// dispersion and a specular edge. On top: tint, a top sheen and the rim light. The compositor also blurs
// behind it (hypr/ishell.lua). Without a capture it falls back to the plain tinted glass. Fades in.
// Settings.liquidGlassMenus (default on): the glass is shayann07/liquidglass's material (components/liquidglass, Apache-2.0) instead of the frost.
Rectangle {
    id: g
    property real pad: 5
    property bool shown: false
    property bool autoShow: true   // fade in when created
    signal request(string name)   // ask the bar to open another menu
    // set by PopupLayer: the screen capture, this panel's top-left on the screen, the screen size
    property var backdrop: null
    property vector2d origin: Qt.vector2d(0, 0)
    property vector2d screenSize: Qt.vector2d(1920, 1080)
    property real refraction: 0.6
    property bool forceFrost: false   // plain wide blur of the backdrop instead of the liquid glass
    default property alias content: holder.data

    implicitHeight: holder.childrenRect.height + pad * 2
    height: implicitHeight
    radius: 12
    color: "transparent"
    border.width: lg ? 0 : 1
    border.color: Theme.glassEdge

    opacity: shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: Theme.normal; easing.type: Easing.OutCubic } }
    // appear once the backdrop frame is in (it is taken while the panel is still invisible); fallback if none arrives
    onBackdropChanged: if (autoShow && backdrop) shown = true
    Timer { interval: 140; running: g.autoShow; onTriggered: g.shown = true }

    MouseArea { anchors.fill: parent }   // clicks on the panel itself do not fall through to the desktop

    readonly property bool lg: Settings.liquidGlassMenus && g.backdrop !== null && !g.forceFrost
    MacGlassFill {   // MacShell's menu glass (components/macglass, MIT): blurred backdrop + its liquidglass.frag + MenuBorder
        anchors.fill: parent
        visible: g.lg && Settings.macGlassMenus
        src: g.lg && Settings.macGlassMenus ? g.backdrop : null
        origin: g.origin
        screen: g.screenSize
        radius: g.radius
        dark: Theme.dark
    }
    LGFill {   // Liquid Glass (components/liquidglass): refracts the captured screen behind the panel
        anchors.fill: parent
        visible: g.lg && !Settings.macGlassMenus
        src: g.lg && !Settings.macGlassMenus ? g.backdrop : null
        origin: g.origin
        screen: g.screenSize
        radius: g.radius
        dark: Theme.dark
    }
    ShaderEffect {   // the frost: the backdrop blurred wide
        anchors.fill: parent
        visible: g.backdrop !== null && !g.lg
        property var src: g.backdrop
        property real radius: g.radius
        property real strength: g.refraction
        property real band: Math.min(g.radius, 14 + g.refraction * 20)
        property vector2d stretch: Qt.vector2d(1, 1)
        property vector2d size: Qt.vector2d(width, height)
        property vector2d origin: g.origin
        property vector2d screen: g.screenSize
        fragmentShader: Qt.resolvedUrl("../shaders/frost.frag.qsb")
    }
    Rectangle {   // the tint: over the blur, under the content (the liquid glass brings its own)
        visible: !g.lg
        anchors.fill: parent; anchors.margins: 1; radius: parent.radius - 1
        color: Theme.glass
    }
    Item {
        id: holder
        x: g.pad; y: g.pad
        width: g.width - g.pad * 2
        height: childrenRect.height
    }
}
