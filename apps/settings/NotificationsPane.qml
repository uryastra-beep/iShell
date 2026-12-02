import QtQuick
import QtQuick.Layouts
import "../../"

// Notifications: Do Not Disturb, where banners show and how. Writes "notifications" in
// ~/.config/ishell/settings.json; the shell's notification server (Notifs.qml) reads it live.
ColumnLayout {
    spacing: 12

    component Heading: Text { color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    component SwitchRow: SettingRow {
        id: sr
        property string key: ""
        property bool value: false
        Toggle { checked: sr.value; onToggled: v => Settings.set("notifications." + sr.key, v) }
    }

    Heading { text: I18n.tr("Focus") }
    Card {
        Layout.fillWidth: true
        SwitchRow {
            key: "dnd"; value: Settings.notifDnd
            title: I18n.tr("Do Not Disturb")
            subtitle: I18n.tr("Banners and sounds stay off; notifications still reach Notification Center. Critical alerts still show.")
            separator: false
        }
    }

    Heading { text: I18n.tr("Notification Style") }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Show banners")
            subtitle: I18n.tr("Top right slides them in under the menu bar, like macOS; Dynamic Island hands them to the island.")
            Select {
                options: [{ value: "corner", label: I18n.tr("Top right") }, { value: "island", label: I18n.tr("Dynamic Island") }]
                value: Settings.notifStyle
                onPicked: v => {
                    SrpSettings.set("island", "replacePopups", v === "island");
                    if (v === "island") {
                        SrpSettings.set("island", "enabled", true);
                        SrpSettings.set("island", "showNotifications", true);
                    }
                }
            }
        }
        SettingRow {
            title: I18n.tr("Banner duration")
            Row {
                spacing: 10
                Slider {
                    anchors.verticalCenter: parent.verticalCenter
                    value: (Settings.notifSeconds - 2) / 13
                    onMoved: v => Settings.set("notifications.seconds", Math.round(2 + v * 13))
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 52; horizontalAlignment: Text.AlignRight
                    text: Settings.notifSeconds + " s"
                    color: Pal.dim; font.family: Pal.font; font.pixelSize: 13
                }
            }
        }
        SwitchRow { key: "previews"; value: Settings.notifPreviews; title: I18n.tr("Show previews")
                    subtitle: I18n.tr("Off shows only the title, not the message.") }
        SwitchRow { key: "sound"; value: Settings.notifSound; title: I18n.tr("Play sound for notifications"); separator: false }
    }
}
