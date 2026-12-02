import QtQuick

// The glass surface every Control Center tile uses.
Rectangle {
    id: s
    color: CC.off
    Rectangle {
        anchors.fill: parent
        radius: s.radius
        color: "transparent"
        border.width: 1
        border.color: Qt.rgba(1, 1, 1, 0.12)
    }
    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: s.radius - 1
        gradient: Gradient {
            GradientStop { position: 0; color: Qt.rgba(1, 1, 1, 0.10) }
            GradientStop { position: 0.4; color: Qt.rgba(1, 1, 1, 0.0) }
        }
    }
}
