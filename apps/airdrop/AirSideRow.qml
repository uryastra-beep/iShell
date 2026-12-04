import QtQuick
import "../mac"

// Sidebar row of the Finder > AirDrop reference: icon + label, the selected one is an indigo gradient pill with a 1 px edge
// and two sparkles. `dot` swaps the icon for a coloured dot (the "Tags" rows); `count` is a small trailing number.
Rectangle {
    id: it
    property bool selected: false
    property string label: ""
    property string symbol: ""
    property bool mark: false
    property color dot: "transparent"
    property string count: ""
    signal clicked()
    readonly property bool hasDot: dot.a > 0
    width: parent ? parent.width : 140; height: 34; radius: 8
    gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: it.selected ? AirStyle.selA : (ma.pressed ? AirStyle.press : (ma.containsMouse ? AirStyle.hover : "transparent")) }
        GradientStop { position: 1; color: it.selected ? AirStyle.selB : (ma.pressed ? AirStyle.press : (ma.containsMouse ? AirStyle.hover : "transparent")) }
    }
    border.width: selected ? 1 : 0; border.color: AirStyle.selEdge
    scale: ma.pressed ? 0.97 : 1
    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }
    Accessible.name: label; Accessible.role: Accessible.Button
    AirMark { visible: it.mark; x: 10; anchors.verticalCenter: parent.verticalCenter; size: 18; color: it.selected ? "#aab4ff" : AirStyle.sys }
    MacIcon { visible: !it.mark && !it.hasDot; x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: it.symbol; size: 18; color: it.selected ? "#aab4ff" : AirStyle.sys }
    Rectangle { visible: it.hasDot; x: 12; anchors.verticalCenter: parent.verticalCenter; width: 12; height: 12; radius: 6; color: it.dot }
    Text {
        x: 38; width: parent.width - 38 - (it.count !== "" ? 24 : 8); anchors.verticalCenter: parent.verticalCenter
        text: it.label; elide: Text.ElideRight; color: it.selected ? "#ffffff" : "#e6e7ef"
        font.family: AirStyle.font; font.pixelSize: AirStyle.tMd; font.weight: it.selected ? Font.Medium : Font.Normal
    }
    Text { visible: it.count !== ""; anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } text: it.count; color: AirStyle.faint; font.family: AirStyle.font; font.pixelSize: AirStyle.tSm }
    AirSpark { visible: it.selected; x: parent.width - 20; y: 6; size: 5; color: "#d4d9ff"; opacity: 0.8 }
    AirSpark { visible: it.selected; x: parent.width - 11; y: 17; size: 3.5; color: "#d4d9ff"; opacity: 0.6 }
    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: it.clicked() }
}
