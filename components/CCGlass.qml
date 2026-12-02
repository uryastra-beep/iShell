import QtQuick
import "../"

// One Liquid Glass piece of the macOS-layout Control Center: a GlassPanel with no padding that takes the screen capture and its
// own screen origin from the Control Center item (`root`), so every tile refracts the part of the screen under it.
GlassPanel {
    id: tl
    property Item root: null
    pad: 0
    autoShow: true
    radius: 20
    refraction: 0.6
    backdrop: root ? root.backdrop : null
    screenSize: root ? root.screenSize : Qt.vector2d(1920, 1080)
    origin: root ? Qt.vector2d(root.origin.x + tl.x, root.origin.y + tl.y) : Qt.vector2d(0, 0)
}
