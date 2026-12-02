import QtQuick
import Quickshell
Rectangle {
    id:g
    property var sourceTexture:null
    property Item sourceSurface:null
    property string shaderPath:""
    readonly property point origin:sourceSurface?mapToItem(sourceSurface,0,0):Qt.point(0,0)
    readonly property bool active:shaderPath!==""&&sourceTexture!==null&&Quickshell.env("QT_QUICK_BACKEND")!=="software"
    radius:15
    color:active?"transparent":CalendarStyle.dark?"#2c2c2e":"#fcfcfc"
    border.width:1;border.color:CalendarStyle.dark?"#626264":"#ccccce"
    ShaderEffect {
        anchors.fill:parent;visible:g.active
        property var src:g.sourceTexture
        property real radius:g.radius
        property real strength:2.5
        property real edge:14
        property real chroma:0.03
        property real blurPx:7
        property real rim:0.18
        property real shade:0.02
        property vector2d size:Qt.vector2d(width,height)
        property vector2d origin:Qt.vector2d(g.origin.x,g.origin.y)
        property vector2d screen:Qt.vector2d(g.sourceSurface?g.sourceSurface.width:1,g.sourceSurface?g.sourceSurface.height:1)
        property vector4d tint:CalendarStyle.dark?Qt.vector4d(0.15,0.15,0.16,0.91):Qt.vector4d(0.99,0.99,0.99,0.91)
        fragmentShader:g.active?"file://"+g.shaderPath:""
    }
}
