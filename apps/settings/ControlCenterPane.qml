import QtQuick
import QtQuick.Layouts
import "../../"

// Control Center: for now, how the menu bar looks. The modules list arrives with the Control Center phase.
ColumnLayout {
    spacing: 8

    Text { text: I18n.tr("Menu Bar"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Text {
        Layout.fillWidth: true
        text: I18n.tr("How the bar at the top of every screen is drawn.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 12; wrapMode: Text.Wrap
    }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Style")
            subtitle: I18n.tr("Liquid Glass floats as a glass capsule; Transparent has no background; Opaque is a dark strip.")
            separator: false
            Select {
                options: [{ value: "glass", label: I18n.tr("Liquid Glass") }, { value: "transparent", label: I18n.tr("Transparent") }, { value: "opaque", label: I18n.tr("Opaque") }]
                value: Settings.menuBarStyle
                onPicked: v => Settings.set("menuBar.style", v)
            }
        }
    }

    Text { Layout.topMargin: 10; text: I18n.tr("Control Center"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Layout")
            subtitle: I18n.tr("Wi-Fi, Bluetooth and screenshots, with Display and Sound sliders.")
            separator: false
            Select {
                options: [{ value: "mac", label: "Mac" }]
                value: Settings.controlLayout
                onPicked: v => Settings.set("control.layout", v)
            }
        }
    }
}
