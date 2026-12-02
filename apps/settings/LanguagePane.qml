import QtQuick
import QtQuick.Layouts
import "../../"

// Language & Region: the language of the menu bar and System Settings.
ColumnLayout {
    id: pane
    spacing: 12

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Interface language")
            subtitle: I18n.tr("Changes the language of the menu bar and System Settings.")
            separator: false
            Select {
                options: [{ value: "en", label: "English" }, { value: "es", label: "Español" }]
                value: Settings.language
                onPicked: v => Settings.set("language", v)
            }
        }
    }
}
