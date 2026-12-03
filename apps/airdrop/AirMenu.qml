import QtQuick
import QtQuick.Controls
import "../mac"

// Popup list (macOS menu): rows with an optional icon or check mark. items: [{label, icon?, check?, tone?, sep?}]
// `chosen(index)` fires with the row index in `items`.
Popup {
    id: m
    property var items: []
    property bool anyCheck: items.some(i => i.check !== undefined)
    property int minWidth: 180
    signal chosen(int index)
    padding: 4; modal: false; focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    enter: Transition { ParallelAnimation { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 } NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 200; easing.type: Easing.OutCubic } } }
    background: Rectangle { radius: 8; color: AirStyle.popup; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.6) }
    contentItem: Column {
        width: m.minWidth
        Repeater {
            model: m.items
            delegate: Item {
                id: row
                required property var modelData
                required property int index
                width: parent.width
                height: modelData.sep ? 9 : 24
                Rectangle { visible: row.modelData.sep === true; x: 8; width: parent.width - 16; height: 1; anchors.verticalCenter: parent.verticalCenter; color: Qt.rgba(1, 1, 1, 0.1) }
                Rectangle {
                    visible: !row.modelData.sep
                    anchors.fill: parent; radius: 5
                    color: ma.containsMouse ? (row.modelData.tone === "bad" ? AirStyle.bad : AirStyle.sys) : "transparent"
                    Row {
                        anchors { left: parent.left; leftMargin: 4; verticalCenter: parent.verticalCenter }
                        spacing: 6
                        Item {
                            visible: m.anyCheck || row.modelData.icon !== undefined
                            width: 16; height: 16
                            MacIcon { visible: row.modelData.check === true; anchors.centerIn: parent; symbol: "checkmark"; size: 13; color: ma.containsMouse ? "#fff" : AirStyle.text }
                            MacIcon { visible: row.modelData.icon !== undefined; anchors.centerIn: parent; symbol: row.modelData.icon || ""; size: 15; color: ma.containsMouse ? "#fff" : (row.modelData.tone === "bad" ? AirStyle.bad : AirStyle.dim) }
                        }
                        Text { text: row.modelData.label || ""; font.family: AirStyle.font; font.pixelSize: AirStyle.tMd
                            color: ma.containsMouse ? "#ffffff" : (row.modelData.tone === "bad" ? AirStyle.bad : AirStyle.text) }
                    }
                    MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: { m.close(); m.chosen(row.index); } }
                }
            }
        }
    }
}
