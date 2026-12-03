import QtQuick

// Tinted pill with a word (never colour alone). tone: gray | green | yellow | red | blue
Rectangle {
    id: b
    property string text: ""
    property string tone: "gray"
    readonly property color c: tone === "green" ? AirStyle.ok : tone === "yellow" ? AirStyle.warn : tone === "red" ? AirStyle.bad : tone === "blue" ? AirStyle.accent : AirStyle.dim
    implicitHeight: 20; implicitWidth: t.implicitWidth + 16; radius: 6
    color: Qt.rgba(c.r, c.g, c.b, 0.11)
    border.width: 1; border.color: Qt.rgba(c.r, c.g, c.b, 0.38)
    Text { id: t; anchors.centerIn: parent; text: b.text; color: b.c; font.family: AirStyle.font; font.pixelSize: AirStyle.tXs; font.weight: Font.DemiBold }
}
