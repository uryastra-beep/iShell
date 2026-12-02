import QtQuick
import "."

// 28x28 button for inside a capsule: SF symbol, hover / pressed / selected states, optional caption chevron.
Item {
    id: b
    property string symbol: ""
    property string tip: ""
    property bool selected: false
    property bool chevron: false
    property real iconSize: 15
    property color ink: MacStyle.icon
    property bool active: true
    signal clicked(var mouse)
    implicitWidth: chevron ? 50 : 28; implicitHeight: 28
    width: implicitWidth; height: implicitHeight
    Rectangle {
        anchors.fill: parent; radius: height / 2
        color: !b.active ? "transparent" : area.pressed ? MacStyle.capsuleHover : b.selected ? MacStyle.segSel : area.containsMouse ? MacStyle.capsuleHover : "transparent"
        Behavior on color { ColorAnimation { duration: 90 } }
    }
    MacIcon { x: b.chevron ? 6 : (b.width - width) / 2; anchors.verticalCenter: parent.verticalCenter; symbol: b.symbol; size: b.iconSize; color: b.active ? b.ink : MacStyle.iconDim }
    MacIcon { visible: b.chevron; x: 30; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.down"; size: 9; color: b.active ? b.ink : MacStyle.iconDim }
    MouseArea { id: area; anchors.fill: parent; hoverEnabled: true; enabled: b.active; onClicked: m => b.clicked(m) }
    Accessible.name: tip
}
