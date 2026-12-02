import QtQuick
import "."

// Floating toolbar capsule (36 high, capsule radius) like Tahoe's grouped toolbar items.
Rectangle {
    id: c
    height: MacStyle.capH; radius: MacStyle.capR
    color: MacStyle.capsule
    border.width: 1; border.color: MacStyle.capsuleEdge
    MacShadow { visible: !MacStyle.dark; radius: parent.radius; spread: 5; offsetY: 2; strength: 0.14 }
}
