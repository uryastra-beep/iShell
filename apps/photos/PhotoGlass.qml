import QtQuick
import Quickshell

// Reuses IShell's existing frosted-glass shader. It samples only this app's media item,
// never the desktop or another window. One shared texture per media view avoids extra captures.
Rectangle {
    id: g
    property var sourceTexture: null
    property Item sourceSurface: null
    property color tint: PhotoStyle.panel
    readonly property bool shaderEnabled: sourceTexture !== null && Quickshell.env("QT_QUICK_BACKEND") !== "software"
    readonly property point sampleOrigin: {
        const localX = x, localY = y;
        return sourceSurface ? mapToItem(sourceSurface, 0, 0) : Qt.point(localX, localY);
    }
    color: "transparent"
    radius: 17
    border.width: 1
    border.color: PhotoStyle.dark ? "#40ffffff" : "#65ffffff"
    ShaderEffect {
        anchors.fill: parent
        visible: g.shaderEnabled
        property var src: g.sourceTexture
        property real radius: g.radius
        property real strength: 0
        property real band: 14
        property vector2d stretch: Qt.vector2d(1, 1)
        property vector2d size: Qt.vector2d(width, height)
        property vector2d origin: Qt.vector2d(g.sampleOrigin.x, g.sampleOrigin.y)
        property vector2d screen: Qt.vector2d(g.sourceSurface ? g.sourceSurface.width : 1, g.sourceSurface ? g.sourceSurface.height : 1)
        fragmentShader: Qt.resolvedUrl("../../shaders/frost.frag.qsb")
    }
    Rectangle { anchors.fill: parent; anchors.margins: 1; radius: g.radius - 1; color: g.tint }
}
