import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower
import "../../"

// Battery: charge, state, time left and health from UPower; power mode from power-profiles-daemon.
ColumnLayout {
    id: pane
    spacing: 12

    readonly property var bat: UPower.displayDevice
    readonly property bool has: bat.ready && bat.isLaptopBattery
    readonly property int pct: has ? Math.round(bat.percentage * 100) : 0

    function duration(seconds) {
        if (!seconds || seconds <= 0) return "";
        const m = Math.round(seconds / 60);
        return m >= 60 ? Math.floor(m / 60) + " h " + (m % 60) + " min" : m + " min";
    }
    function stateText() {
        switch (bat.state) {
        case UPowerDeviceState.Charging: return I18n.tr("Charging");
        case UPowerDeviceState.Discharging: return I18n.tr("On battery");
        case UPowerDeviceState.FullyCharged: return I18n.tr("Fully charged");
        case UPowerDeviceState.Empty: return I18n.tr("Empty");
        default: return "—";
        }
    }
    function profileId(p) { return p === PowerProfile.PowerSaver ? "saver" : p === PowerProfile.Performance ? "performance" : "balanced"; }

    Card {
        Layout.fillWidth: true
        visible: pane.has
        SettingRow {
            title: I18n.tr("Charge")
            Row {
                spacing: 10
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 140; height: 8; radius: 4; color: Pal.dark ? "#4a4846" : "#d6d2ca"
                    Rectangle { width: parent.width * pane.pct / 100; height: parent.height; radius: 4
                                color: pane.pct <= 15 && pane.bat.state !== UPowerDeviceState.Charging ? "#ff453a" : "#30d158" }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: pane.pct + "%"; color: Pal.text; font.family: Pal.font; font.pixelSize: 13 }
            }
        }
        SettingRow { title: I18n.tr("Status"); Text { text: pane.stateText(); color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 } }
        SettingRow {
            visible: pane.duration(pane.bat.state === UPowerDeviceState.Charging ? pane.bat.timeToFull : pane.bat.timeToEmpty) !== ""
            title: pane.bat.state === UPowerDeviceState.Charging ? I18n.tr("Time until full") : I18n.tr("Time remaining")
            Text { text: pane.duration(pane.bat.state === UPowerDeviceState.Charging ? pane.bat.timeToFull : pane.bat.timeToEmpty); color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
        }
        SettingRow {
            visible: pane.bat.healthSupported
            title: I18n.tr("Battery health")
            separator: false
            Text { text: Math.round(pane.bat.healthPercentage) + "%"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
        }
    }
    Text {
        visible: !pane.has
        text: I18n.tr("No battery found: this computer runs on mains power.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 13
    }

    Text { text: I18n.tr("Power Mode"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Profile")
            subtitle: I18n.tr("Performance and Power Saver come from the system power service.")
            separator: false
            Select {
                options: [{ value: "saver", label: I18n.tr("Power Saver") }, { value: "balanced", label: I18n.tr("Balanced") }]
                    .concat(PowerProfiles.hasPerformanceProfile ? [{ value: "performance", label: I18n.tr("Performance") }] : [])
                value: pane.profileId(PowerProfiles.profile)
                onPicked: v => PowerProfiles.profile = v === "saver" ? PowerProfile.PowerSaver : v === "performance" ? PowerProfile.Performance : PowerProfile.Balanced
            }
        }
    }
}
