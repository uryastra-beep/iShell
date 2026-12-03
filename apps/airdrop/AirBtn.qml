import QtQuick

// Text button. kind: primary (AirDrop blue), secondary (flat raised), danger.
Rectangle {
    id: b
    property string text: ""
    property string kind: "secondary"
    property bool busy: false
    property bool enabled2: true
    property bool compact: false
    signal clicked()
    implicitHeight: compact ? 24 : 32
    implicitWidth: lbl.implicitWidth + (compact ? 20 : 32)
    radius: compact ? 6 : 7
    opacity: enabled2 ? 1 : 0.45
    color: kind === "primary" ? "transparent"
         : kind === "danger" ? Qt.rgba(1, 0.41, 0.38, ma.containsMouse ? 0.26 : 0.16)
         : (ma.pressed ? AirStyle.press : (ma.containsMouse ? AirStyle.glassHover : AirStyle.glass))
    border.width: kind === "primary" ? 1 : 0
    border.color: Qt.rgba(10 / 255, 100 / 255, 230 / 255, 0.55)
    Accessible.name: text; Accessible.role: Accessible.Button
    scale: ma.pressed && enabled2 ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Rectangle {
        visible: b.kind === "primary"
        anchors.fill: parent; radius: b.radius; z: -1
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: ma.containsMouse ? "#3a9bff" : "#0a84ff" }
            GradientStop { position: 0.5; color: ma.containsMouse ? "#0a84ff" : "#3a9bff" }
            GradientStop { position: 1.0; color: ma.containsMouse ? "#3a9bff" : "#0a84ff" }
        }
    }
    Text {
        id: lbl
        anchors.centerIn: parent
        text: b.text; font.family: AirStyle.font; font.pixelSize: b.compact ? AirStyle.tSm : AirStyle.tMd; font.weight: Font.DemiBold
        color: b.kind === "primary" ? "#f3f8ff" : (b.kind === "danger" ? AirStyle.bad : AirStyle.text)
    }
    Rectangle {   // busy sweep
        visible: b.busy; anchors.fill: parent; radius: b.radius; color: "transparent"; clip: true
        Rectangle { id: sweep; width: parent.width * 0.4; height: parent.height; color: Qt.rgba(1, 1, 1, 0.25); x: -width
            NumberAnimation on x { running: b.busy; from: -sweep.width; to: b.width; duration: 1200; loops: Animation.Infinite } }
    }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; enabled: b.enabled2 && !b.busy; onClicked: b.clicked() }
}
