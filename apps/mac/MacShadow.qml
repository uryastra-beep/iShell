import QtQuick

// Soft drop shadow made of stacked translucent rounded rectangles (no ShaderEffect: renders everywhere, costs nothing at rest).
Item {
    id: s
    property real radius: 12
    property real spread: 14
    property real offsetY: 6
    property real strength: 0.28
    z: -1
    anchors.fill: parent
    Repeater {
        model: 6
        Rectangle {
            required property int index
            readonly property real g: (index + 1) / 6 * s.spread
            x: -g; y: -g + s.offsetY; width: s.width + 2 * g; height: s.height + 2 * g
            radius: s.radius + g
            color: Qt.rgba(0, 0, 0, s.strength / 6 * (1 - index / 8))
        }
    }
}
