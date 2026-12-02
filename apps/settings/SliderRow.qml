import QtQuick
import "../../"

// A slider row bound to one number of ~/.config/ishell/desktop.json.
SettingRow {
    id: row
    property string section: ""
    property string key: ""
    property real def: 0
    property real from: 0
    property real to: 100
    property real step: 1
    property string unit: ""
    readonly property real current: Number(SrpSettings.get(row.section, row.key, row.def))
    Row {
        spacing: 10
        Slider {
            anchors.verticalCenter: parent.verticalCenter
            value: (row.current - row.from) / (row.to - row.from)
            onMoved: v => SrpSettings.set(row.section, row.key, Math.round((row.from + v * (row.to - row.from)) / row.step) * row.step)
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            width: 52; horizontalAlignment: Text.AlignRight
            text: Math.round(row.current * 100) / 100 + row.unit
            color: Pal.dim; font.family: Pal.font; font.pixelSize: 13
        }
    }
}
