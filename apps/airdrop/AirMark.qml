import QtQuick
import QtQuick.Shapes

// The AirDrop glyph: the same drawing as AirdropMark.svelte (viewBox 12 20 96 96, round caps, stroke 8).
Item {
    id: m
    property real size: 24
    property color color: "#ffffff"
    width: size; height: size
    readonly property real k: size / 96
    Item {
        x: -12 * m.k; y: -20 * m.k; width: 120; height: 120
        scale: m.k; transformOrigin: Item.TopLeft
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath { strokeColor: m.color; strokeWidth: 8; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathSvg { path: "M47.3 86.7A18 18 0 1 1 72.7 86.7" } }
            ShapePath { strokeColor: m.color; strokeWidth: 8; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathSvg { path: "M38.8 95.2A30 30 0 1 1 81.2 95.2" } }
            ShapePath { strokeColor: m.color; strokeWidth: 8; fillColor: "transparent"; capStyle: ShapePath.RoundCap; PathSvg { path: "M30.3 103.7A42 42 0 1 1 89.7 103.7" } }
            ShapePath { strokeColor: "transparent"; fillColor: m.color; PathSvg { path: "M51.5 74a8.5 8.5 0 1 0 17 0a8.5 8.5 0 1 0 -17 0Z" } }
        }
    }
}
