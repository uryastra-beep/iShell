import QtQuick
import "."

// Alert / sheet (macOS 27 alert: centered, radius ~26, icon + bold title + secondary message + buttons).
Item {
    id: d
    property bool open: false
    property string title: ""
    property string message: ""
    property string icon: ""            // SF symbol shown as the alert glyph
    default property alias buttons: btnRow.data
    anchors.fill: parent
    visible: open
    z: 300
    Rectangle { anchors.fill: parent; color: MacStyle.scrim; MouseArea { anchors.fill: parent } }
    Rectangle {
        anchors.centerIn: parent
        width: 260; height: body.height + 36; radius: 26
        color: MacStyle.dark ? "#2b2b2d" : "#f6f6f6"; border.width: 1; border.color: MacStyle.panelEdge
        MacShadow { radius: 26; spread: 22; offsetY: 10; strength: 0.4 }
        Column {
            id: body
            x: 16; y: 20; width: parent.width - 32; spacing: 8
            MacIcon { visible: d.icon !== ""; anchors.horizontalCenter: parent.horizontalCenter; symbol: d.icon; size: 34; color: MacStyle.dim }
            Text { width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: d.title
                font.family: MacStyle.font; font.pixelSize: 13; font.weight: Font.Bold; color: MacStyle.text }
            Text { visible: d.message !== ""; width: parent.width; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: d.message
                font.family: MacStyle.font; font.pixelSize: 12; color: MacStyle.dim }
            Item { width: 1; height: 6 }
            Grid {
                id: btnRow; property bool fillButtons: true; width: parent.width
                columns: children.length === 2 ? 2 : 1; columnSpacing: 8; rowSpacing: 6
                layoutDirection: children.length === 2 ? Qt.RightToLeft : Qt.LeftToRight     // side by side: Cancel left, preferred right (kit: Alerts Side by Side 260x170)
                readonly property real cellW: columns === 2 ? (width - columnSpacing) / 2 : width
            }
        }
    }
}
