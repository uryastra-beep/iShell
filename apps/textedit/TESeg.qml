import QtQuick
import "../mac"

// Segmented group of toggle buttons in the format bar (B I U S, alignment). `items`: [{ ic or label, on, tip }]; selected one is filled.
Rectangle {
    id: s
    property var items: []
    property bool accentSelected: false    // alignment group: selected = accent fill, white glyph
    signal toggled(int index)
    height: 22; radius: 7; width: items.length * 26 + 2
    color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.10) : "#ffffff"; border.width: 1; border.color: MacStyle.capsuleEdge
    Repeater {
        model: s.items
        delegate: Item {
            required property var modelData
            required property int index
            x: 1 + index * 26; y: 1; width: 26; height: 20
            Rectangle {
                anchors.fill: parent; radius: 6
                color: modelData.on ? (s.accentSelected ? MacStyle.accent : MacStyle.segSel) : (area.containsMouse ? MacStyle.capsuleHover : "transparent")
            }
            Text { visible: !!modelData.label; anchors.centerIn: parent; text: modelData.label || ""
                font.family: modelData.mono ? "monospace" : MacStyle.font; font.pixelSize: 13
                font.bold: modelData.label === "B"; font.italic: modelData.label === "I"; font.underline: modelData.label === "U"; font.strikeout: modelData.label === "S"
                color: modelData.on && s.accentSelected ? "white" : MacStyle.text }
            MacIcon { visible: !!modelData.ic; anchors.centerIn: parent; symbol: modelData.ic || ""; size: 13; color: modelData.on && s.accentSelected ? "white" : MacStyle.text }
            MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: s.toggled(index) }
        }
    }
}
