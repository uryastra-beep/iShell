import QtQuick
import "../../"

// A switch row bound to one key of ~/.config/ishell/desktop.json.
SettingRow {
    id: row
    property string section: ""
    property string key: ""
    property bool def: false
    Toggle {
        checked: SrpSettings.get(row.section, row.key, row.def) === true
        onToggled: v => SrpSettings.set(row.section, row.key, v)
    }
}
