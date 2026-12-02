import QtQuick
import QtQuick.Layouts
import "../../"

// Desktop & Dock: the options of the independent macOS Dock (ishell-dock), "macDock" in
// ~/.config/ishell/desktop.json. The Dock reloads them as soon as they change.
ColumnLayout {
    spacing: 12

    Text { text: I18n.tr("Astrax Dock"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        ToggleRow { section: "macDock"; key: "enabled"; def: true; title: I18n.tr("Show the Dock") }
        ToggleRow { section: "macDock"; key: "autoHide"; def: false; title: I18n.tr("Automatically hide and show the Dock") }
        ToggleRow { section: "macDock"; key: "showInDesktop"; def: false; title: I18n.tr("Keep visible on an empty desktop") }
        SettingRow {
            title: I18n.tr("On which screen")
            subtitle: I18n.tr("Which screens keep the Dock when they have no windows.")
            visible: SrpSettings.get("macDock", "showInDesktop", false) === true
            Select {
                options: [{ value: "all", label: I18n.tr("Both") }, { value: "hdmi", label: "HDMI" }, { value: "laptop", label: I18n.tr("Laptop") }]
                value: SrpSettings.get("macDock", "desktopScreens", "all")
                onPicked: v => SrpSettings.set("macDock", "desktopScreens", v)
            }
        }
        ToggleRow { section: "macDock"; key: "allScreens"; def: false; title: I18n.tr("Show on all displays") }
        ToggleRow { section: "macDock"; key: "reserveSpace"; def: false; title: I18n.tr("Reserve space for the Dock"); separator: false
                    subtitle: I18n.tr("Windows do not go under it. Does not apply with auto-hide.") }
    }

    Text { text: I18n.tr("Window Buttons"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Red button quits the app")
            subtitle: I18n.tr("Closes the app for good, even one that would stay in the tray (Claude, ChatGPT...). If the app asks to save first, it waits for you.")
            Toggle { checked: Settings.redQuits; onToggled: v => Settings.set("windows.redQuits", v) }
        }
        SettingRow {
            title: I18n.tr("Yellow button sends the window to the tray")
            subtitle: I18n.tr("The window hides and its icon appears greyed out in the tray menu; click it there to bring the window back.")
            separator: false
            Toggle { checked: Settings.yellowToTray; onToggled: v => Settings.set("windows.yellowToTray", v) }
        }
    }

    Text { text: I18n.tr("Look"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        ToggleRow { section: "macDock"; key: "glass"; def: true; title: I18n.tr("Liquid Glass") }
        SliderRow { section: "macDock"; key: "iconSize"; def: 48; from: 32; to: 96; step: 2; unit: " px"; title: I18n.tr("Size") }
        ToggleRow { section: "macDock"; key: "magnification"; def: true; title: I18n.tr("Magnification") }
        SliderRow { section: "macDock"; key: "zoom"; def: 155; from: 110; to: 200; step: 5; unit: "%"; title: I18n.tr("Magnification amount"); separator: false }
    }

    Text { text: I18n.tr("Icon tint"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Tinted icons")
            subtitle: I18n.tr("iOS-style: dark tile, glyph in one colour.")
            separator: SrpSettings.get("macDock", "iconTint", "off") === "fixed"
            Select {
                options: [{ value: "off", label: I18n.tr("Off") }, { value: "fixed", label: I18n.tr("Fixed") }, { value: "follow", label: "Astrax" }]
                value: SrpSettings.get("macDock", "iconTint", "off")
                onPicked: v => SrpSettings.set("macDock", "iconTint", v)
            }
        }
        SettingRow {
            title: I18n.tr("Tint colour")
            separator: false
            visible: SrpSettings.get("macDock", "iconTint", "off") === "fixed"
            Row {
                spacing: 6
                Repeater {
                    model: ["#9566ff", "#bc8cff", "#6c8cf0", "#4fb3d9", "#4fd1a1", "#e0a14f", "#ef7a6c", "#e56fb0"]
                    delegate: Rectangle {
                        required property string modelData
                        width: 18; height: 18; radius: 9; color: modelData
                        border.width: SrpSettings.get("macDock", "iconTintColor", "#9566ff") === modelData ? 2 : 0
                        border.color: Pal.text
                        MouseArea { anchors.fill: parent; onClicked: SrpSettings.set("macDock", "iconTintColor", modelData) }
                    }
                }
            }
        }
    }

    Text { text: I18n.tr("Behavior"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        ToggleRow { section: "macDock"; key: "showRunning"; def: true; title: I18n.tr("Show running apps") }
        ToggleRow { section: "macDock"; key: "indicators"; def: true; title: I18n.tr("Show indicators for open apps") }
        ToggleRow { section: "macDock"; key: "showLabels"; def: true; title: I18n.tr("Show app name on hover") }
        SliderRow { section: "macDock"; key: "hideDelay"; def: 650; from: 150; to: 2000; step: 50; unit: " ms"; title: I18n.tr("Auto-hide delay"); separator: false }
    }
    Text {
        Layout.fillWidth: true
        text: I18n.tr("Drag an icon in the Dock to reorder it; right-click an app to pin or unpin it.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 12; wrapMode: Text.Wrap
    }
}
