import QtQuick

// Segmented control: equal-width segments with a sliding indicator.
Rectangle {
    id: g
    property var options: []
    property string value: ""
    property string tip: ""
    signal picked(string v)
    readonly property int idx: Math.max(0, options.findIndex(o => o.value === value))
    implicitHeight: 34; radius: 7; color: AirStyle.glass
    border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
    Accessible.name: tip
    Rectangle {
        y: 3; height: parent.height - 6; radius: 5
        width: (parent.width - 6) / Math.max(1, g.options.length)
        x: 3 + g.idx * width
        color: AirStyle.sel
        Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
    }
    Row {
        x: 3; y: 3; width: parent.width - 6; height: parent.height - 6
        Repeater {
            model: g.options
            delegate: Item {
                required property var modelData
                width: parent.width / Math.max(1, g.options.length); height: parent.height
                Text {
                    anchors.centerIn: parent; text: parent.modelData.label; elide: Text.ElideRight
                    font.family: AirStyle.font; font.pixelSize: AirStyle.tSm; font.weight: Font.Medium
                    color: g.value === parent.modelData.value ? AirStyle.text : AirStyle.dim
                }
                MouseArea { anchors.fill: parent; onClicked: g.picked(parent.modelData.value) }
            }
        }
    }
}
