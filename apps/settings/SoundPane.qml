import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Pipewire
import "../../"

// Sound: pick the output and input device, set volume and mute. All real PipeWire nodes.
ColumnLayout {
    id: pane
    spacing: 12

    // audio properties are only readable on tracked nodes
    PwObjectTracker { objects: Pipewire.nodes.values }

    readonly property var sinks: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    readonly property var sources: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio && n.name.indexOf("monitor") < 0)
    readonly property var out: Pipewire.defaultAudioSink
    readonly property var inp: Pipewire.defaultAudioSource
    function label(n) { return n.description || n.nickname || n.name; }

    component DeviceList: Card {
        id: list
        property var devices: []
        property var current: null
        signal choose(var node)
        Layout.fillWidth: true
        Repeater {
            model: list.devices
            delegate: SettingRow {
                required property var modelData
                required property int index
                title: pane.label(modelData)
                separator: index < list.devices.length - 1
                clickable: true
                onActivated: list.choose(modelData)
                Text {
                    visible: list.current && list.current.id === modelData.id
                    text: "\u{f012c}"; color: Pal.accent; font.family: Theme.iconFont; font.pixelSize: 16
                }
            }
        }
    }

    Text { text: I18n.tr("Output"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    DeviceList { devices: pane.sinks; current: pane.out; onChoose: n => Pipewire.preferredDefaultAudioSink = n }
    Card {
        Layout.fillWidth: true
        visible: pane.out && pane.out.audio
        SettingRow {
            title: I18n.tr("Output volume")
            Row {
                spacing: 10
                Slider { anchors.verticalCenter: parent.verticalCenter; value: pane.out && pane.out.audio ? Math.min(1, pane.out.audio.volume) : 0
                         onMoved: v => { if (pane.out && pane.out.audio) pane.out.audio.volume = v; } }
                Text { anchors.verticalCenter: parent.verticalCenter; width: 36; horizontalAlignment: Text.AlignRight
                       text: pane.out && pane.out.audio ? Math.round(pane.out.audio.volume * 100) + "%" : ""
                       color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
            }
        }
        SettingRow {
            title: I18n.tr("Mute"); separator: false
            Toggle { checked: pane.out && pane.out.audio ? pane.out.audio.muted : false
                     onToggled: v => { if (pane.out && pane.out.audio) pane.out.audio.muted = v; } }
        }
    }

    Text { text: I18n.tr("Input"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    DeviceList { devices: pane.sources; current: pane.inp; onChoose: n => Pipewire.preferredDefaultAudioSource = n }
    Card {
        Layout.fillWidth: true
        visible: pane.inp && pane.inp.audio
        SettingRow {
            title: I18n.tr("Input volume")
            Row {
                spacing: 10
                Slider { anchors.verticalCenter: parent.verticalCenter; value: pane.inp && pane.inp.audio ? Math.min(1, pane.inp.audio.volume) : 0
                         onMoved: v => { if (pane.inp && pane.inp.audio) pane.inp.audio.volume = v; } }
                Text { anchors.verticalCenter: parent.verticalCenter; width: 36; horizontalAlignment: Text.AlignRight
                       text: pane.inp && pane.inp.audio ? Math.round(pane.inp.audio.volume * 100) + "%" : ""
                       color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
            }
        }
        SettingRow {
            title: I18n.tr("Mute"); separator: false
            Toggle { checked: pane.inp && pane.inp.audio ? pane.inp.audio.muted : false
                     onToggled: v => { if (pane.inp && pane.inp.audio) pane.inp.audio.muted = v; } }
        }
    }
}
