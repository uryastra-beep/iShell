import QtQuick
import "."

// Popup menu surface (macOS 27 kit: radius 12, 5px inner padding).
Rectangle {
    id: m
    default property alias rows: col.data
    z: 200
    width: 220; height: col.height + 12; radius: 12
    color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
    MacShadow { radius: 12; spread: 16; offsetY: 6; strength: 0.34 }
    MouseArea { anchors.fill: parent }
    Column { id: col; x: 5; y: 6; width: parent.width - 10 }
}
