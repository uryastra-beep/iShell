import QtQuick
import "../mac"

// Colour popover measured from the Freeform reference (two rows of six swatches + "More Colors").
Rectangle {
    id: p
    property string current: ""
    property bool showMore: true
    signal picked(string color)
    signal moreRequested()
    property bool white: false          // the reference has 11 swatches (first cell of row one is empty); the Format panel fills it with white
    readonly property var row1: [p.white ? "#ffffff" : "", "#bfbfbf", "#181617", "#60e1c5", "#ec4491", "#60259d"]
    readonly property var row2: ["#db2e2a", "#fb8f08", "#edce40", "#71d273", "#59d6ff", "#3264fb"]
    width: 156; height: showMore ? 108 : 78; radius: 12
    color: MacStyle.dark ? "#2b2b2d" : "#fdfdfd"; border.width: 1; border.color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    MacShadow { radius: 12; spread: 12; offsetY: 4; strength: 0.22 }
    MouseArea { anchors.fill: parent }
    Grid {
        x: 12; y: 12; columns: 6; spacing: 6
        Repeater {
            model: p.row1.concat(p.row2)
            Item {
                required property string modelData
                width: 18; height: 18
                Rectangle { visible: modelData !== ""; anchors.fill: parent; radius: 9; color: modelData; border.width: modelData === "#ffffff" ? 1 : 0; border.color: Qt.rgba(0, 0, 0, 0.18) }
                Rectangle { visible: modelData !== "" && p.current.toLowerCase() === modelData; anchors.centerIn: parent; width: 26; height: 26; radius: 13; color: "transparent"; border.width: 2; border.color: modelData === "#ffffff" ? "#8a8a8e" : modelData }
                MouseArea { enabled: modelData !== ""; anchors.fill: parent; anchors.margins: -2; onClicked: p.picked(modelData) }
            }
        }
    }
    Rectangle {
        visible: p.showMore; x: 12; y: 72; width: parent.width - 24; height: 24; radius: 7
        color: MacStyle.field
        Text { anchors.centerIn: parent; text: "More Colors"; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 12; font.weight: Font.Medium }
        MouseArea { anchors.fill: parent; onClicked: p.moreRequested() }
    }
}
