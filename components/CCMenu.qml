import QtQuick
import "../"

// Popover menu (Screenshot / Wi-Fi / Bluetooth): rows with an optional check, icon, subtitle and separators.
Rectangle {
    id: pm
    property var items: []          // [{t, s, checked, sep, icon, id}]
    signal picked(var it)
    width: 248
    radius: 26
    height: col.height + 12
    color: Qt.rgba(0.30, 0.30, 0.33, 0.80)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, 0.16)
    opacity: 0
    scale: 0.94
    transformOrigin: Item.TopRight
    Component.onCompleted: { opacity = 1; scale = 1; }
    Behavior on opacity { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
    MouseArea { anchors.fill: parent }
    Column {
        id: col
        x: 8
        y: 6
        width: parent.width - 16
        Repeater {
            model: pm.items
            delegate: Item {
                id: row
                required property var modelData
                width: col.width
                height: row.modelData.sep ? 9 : (row.modelData.s ? 54 : 44)
                Rectangle { visible: !!row.modelData.sep; anchors.verticalCenter: parent.verticalCenter; x: 8; width: parent.width - 16; height: 1; color: Qt.rgba(1, 1, 1, 0.14) }
                Rectangle { visible: !row.modelData.sep && ra.pressed; anchors.fill: parent; radius: 20; color: Qt.rgba(1, 1, 1, 0.20) }
                CCIcon { visible: !!row.modelData.checked; x: 14; anchors.verticalCenter: parent.verticalCenter; name: "checkmark"; size: 14 }
                CCIcon { visible: !!row.modelData.icon; x: 40; anchors.verticalCenter: parent.verticalCenter; name: row.modelData.icon || "wifi"; size: 18 }
                Column {
                    visible: !row.modelData.sep
                    x: row.modelData.icon ? 70 : 40
                    width: parent.width - x - 10
                    anchors.verticalCenter: parent.verticalCenter
                    CCText { width: parent.width; text: row.modelData.t || ""; font.pixelSize: 15 }
                    CCText { visible: !!row.modelData.s; width: parent.width; text: row.modelData.s || ""; font.pixelSize: 12; color: Qt.rgba(1, 1, 1, 0.6) }
                }
                MouseArea { id: ra; anchors.fill: parent; enabled: !row.modelData.sep; onClicked: pm.picked(row.modelData) }
            }
        }
    }
}
