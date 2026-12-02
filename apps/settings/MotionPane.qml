import QtQuick
import QtQuick.Layouts
import "../../"

// Blur motion: the "motionBlur" options in ~/.config/ishell/desktop.json (same keys as Astrax).
ColumnLayout {
    spacing: 12

    Card {
        Layout.fillWidth: true
        ToggleRow { section: "motionBlur"; key: "enabled"; def: false; separator: SrpSettings.get("motionBlur", "enabled", false) === true
                    title: I18n.tr("Blur motion")
                    subtitle: I18n.tr("Off by default. Turn it on to choose what gets it.") }
        SliderRow { visible: SrpSettings.get("motionBlur", "enabled", false) === true; section: "motionBlur"; key: "strength"; def: 60; from: 10; to: 150; step: 5; unit: " %"
                    title: I18n.tr("Strength"); separator: false }
    }

    Text {
        visible: SrpSettings.get("motionBlur", "enabled", false) === true
        text: I18n.tr("What gets it")
        color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold
    }
    Card {
        Layout.fillWidth: true
        visible: SrpSettings.get("motionBlur", "enabled", false) === true
        ToggleRow { section: "motionBlur"; key: "dock"; def: true; title: I18n.tr("Dock") }
        ToggleRow { section: "motionBlur"; key: "island"; def: true; title: I18n.tr("Dynamic Island") }
        ToggleRow { section: "motionBlur"; key: "widgets"; def: true; title: I18n.tr("Widgets"); separator: false }
    }
}
