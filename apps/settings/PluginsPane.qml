import QtQuick
import QtQuick.Layouts
import "../../"

// Plugins: optional add-ons from <iShell>/plugins. All off until you turn them on; each one lists its own options.
ColumnLayout {
    spacing: 12

    Text {
        Layout.fillWidth: true; wrapMode: Text.Wrap
        text: I18n.tr("Plugins are optional. They are off by default and load only when you turn them on. A plugin runs with the shell's own rights, so only enable ones you trust.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 12
    }
    Text {
        visible: PluginList.manifests.length === 0
        text: I18n.tr("No plugins found in the plugins folder.")
        color: Pal.dim; font.family: Pal.font; font.pixelSize: 13
    }

    Repeater {
        model: PluginList.manifests
        delegate: ColumnLayout {
            id: plug
            required property var modelData
            readonly property string pid: modelData.id
            readonly property bool on: Settings.plugin(pid, "enabled", false) === true
            Layout.fillWidth: true
            spacing: 8

            Card {
                Layout.fillWidth: true
                SettingRow {
                    title: (plug.modelData.name || plug.pid) + (plug.modelData.version ? "  " + plug.modelData.version : "")
                    subtitle: plug.modelData.description || ""
                    separator: plug.on && (plug.modelData.options || []).length > 0
                    Toggle { checked: plug.on; onToggled: v => Settings.set("plugins." + plug.pid + ".enabled", v) }
                }
                Repeater {
                    model: plug.on ? (plug.modelData.options || []) : []
                    delegate: SettingRow {
                        id: opt
                        required property var modelData
                        required property int index
                        readonly property string k: modelData.key
                        readonly property var cur: Settings.plugin(plug.pid, k, modelData.def)
                        title: modelData.label || k
                        subtitle: modelData.hint || ""
                        separator: index < (plug.modelData.options || []).length - 1
                        Toggle {
                            visible: opt.modelData.type === "toggle"
                            checked: opt.cur === true
                            onToggled: v => Settings.set("plugins." + plug.pid + "." + opt.k, v)
                        }
                        Select {
                            visible: opt.modelData.type === "select"
                            options: opt.modelData.choices || []
                            value: String(opt.cur)
                            onPicked: v => Settings.set("plugins." + plug.pid + "." + opt.k, v)
                        }
                        Row {
                            visible: opt.modelData.type === "slider"
                            spacing: 10
                            Slider {
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property real lo: opt.modelData.from !== undefined ? opt.modelData.from : 0
                                readonly property real hi: opt.modelData.to !== undefined ? opt.modelData.to : 100
                                readonly property real st: opt.modelData.step || 1
                                value: (Number(opt.cur) - lo) / (hi - lo)
                                onMoved: v => Settings.set("plugins." + plug.pid + "." + opt.k, Math.round((lo + v * (hi - lo)) / st) * st)
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 56; horizontalAlignment: Text.AlignRight
                                text: Math.round(Number(opt.cur) * 100) / 100 + (opt.modelData.unit || "")
                                color: Pal.dim; font.family: Pal.font; font.pixelSize: 13
                            }
                        }
                    }
                }
            }
        }
    }
}
