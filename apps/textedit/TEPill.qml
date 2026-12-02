import QtQuick
import "../mac"

// Format-bar pop-up button ("Helvetica ⇅"): pill with text and up/down chevrons.
Rectangle {
    id: p
    property string text: ""
    property bool stepper: true          // up/down chevrons (pop-up) or single down chevron
    property bool open: false
    property string symbol: ""
    signal clicked()
    implicitWidth: 100; height: 22; radius: 11
    color: MacStyle.dark ? Qt.rgba(1, 1, 1, area.containsMouse ? 0.16 : 0.10) : (area.containsMouse ? "#f2f2f2" : "#ffffff")
    border.width: 1; border.color: MacStyle.capsuleEdge
    MacIcon { visible: p.symbol !== ""; x: 8; anchors.verticalCenter: parent.verticalCenter; symbol: p.symbol; size: 14; color: MacStyle.text }
    Text { x: p.symbol !== "" ? 28 : 9; width: parent.width - x - 22; anchors.verticalCenter: parent.verticalCenter; elide: Text.ElideRight; text: p.text
        color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 12 }
    MacIcon { anchors { right: parent.right; rightMargin: 7; verticalCenter: parent.verticalCenter } symbol: p.stepper ? "chevron.up.chevron.down" : "chevron.down"; size: p.stepper ? 10 : 8; color: MacStyle.dim }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; onClicked: p.clicked() }
}
