import QtQuick
import Quickshell.Services.UPower
import "../../"
import "../../components"

// Battery menu: state, time left, power mode.
GlassPanel {
    id: m
    width: 250
    signal done()

    readonly property var bat: UPower.displayDevice
    readonly property int pct: bat.ready ? Math.round(bat.percentage * 100) : 0
    readonly property bool charging: bat.state === UPowerDeviceState.Charging
    function duration(seconds) {
        if (!seconds || seconds <= 0) return "";
        const mins = Math.round(seconds / 60);
        return mins >= 60 ? Math.floor(mins / 60) + ":" + String(mins % 60).padStart(2, "0") : mins + " min";
    }
    readonly property string timeText: duration(charging ? bat.timeToFull : bat.timeToEmpty)

    Column {
        width: parent.width
        MenuRow { text: I18n.tr("Battery") + ": " + m.pct + "%" + (m.charging ? " · " + I18n.tr("Charging") : ""); enabled: false }
        MenuRow { visible: m.timeText !== ""; height: visible ? implicitHeight : 0; enabled: false
                  text: (m.charging ? I18n.tr("Time until full") : I18n.tr("Time remaining")) + ": " + m.timeText }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Power Mode"); enabled: false }
        MenuRow {
            text: I18n.tr("Power Saver"); glyph: PowerProfiles.profile === PowerProfile.PowerSaver ? "\u{f012c}" : ""
            onTriggered: { PowerProfiles.profile = PowerProfile.PowerSaver; m.done(); }
        }
        MenuRow {
            text: I18n.tr("Balanced"); glyph: PowerProfiles.profile === PowerProfile.Balanced ? "\u{f012c}" : ""
            onTriggered: { PowerProfiles.profile = PowerProfile.Balanced; m.done(); }
        }
        MenuRow {
            visible: PowerProfiles.hasPerformanceProfile; height: visible ? implicitHeight : 0
            text: I18n.tr("Performance"); glyph: PowerProfiles.profile === PowerProfile.Performance ? "\u{f012c}" : ""
            onTriggered: { PowerProfiles.profile = PowerProfile.Performance; m.done(); }
        }
        MenuRow { separator: true }
        MenuRow { text: I18n.tr("Battery Settings…"); onTriggered: { Sys.openSettings("battery"); m.done(); } }
    }
}
