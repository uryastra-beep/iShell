import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// Appearance: Light / Dark / Auto and the accent colour, like System Settings.
ColumnLayout {
    id: pane
    spacing: 12

    Process { id: cursorJob; property string which: "apple"; command: ["sh", Quickshell.shellPath("scripts/cursor-apply.sh"), cursorJob.which] }
    Process { id: winJob; property int a: 95; property int i: 85; command: ["sh", Quickshell.shellPath("scripts/windows-apply.sh"), String(winJob.a), String(winJob.i)] }
    Timer { id: winTimer; interval: 120; onTriggered: { winJob.running = false; winJob.running = true; } }
    function setWindows(active, inactive) {
        Settings.set("windows.active", active); Settings.set("windows.inactive", inactive);
        winJob.a = active; winJob.i = inactive; winTimer.restart();
    }
    property bool cursorAdvanced: false
    readonly property var shapeIds: ["arrow", "hand", "text", "grab", "resize", "crosshair", "wait", "help", "forbidden", "dnd", "zoom", "pencil"]
    Process { id: shapesJob; property string list: "arrow"; command: ["sh", Quickshell.shellPath("scripts/cursor-apply.sh"), "apple", shapesJob.list] }
    function toggleShape(id, on) {
        const now = pane.shapeIds.filter(i => i === id ? on : Settings.cursorShapeOn(i));
        if (now.length < 1) return;   // at least one must stay on
        Settings.set("cursor.shapes." + id, on);
        shapesJob.list = now.join(",");   // pass the list directly: settings.json is written asynchronously
        shapesJob.running = false;
        shapesJob.running = true;
    }
    function setCursor(id) {
        Settings.set("cursor.theme", id);
        cursorJob.which = id;
        cursorJob.running = false;
        cursorJob.running = true;
    }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Appearance")
            implicitHeight: 112
            Row {
                spacing: 14
                Repeater {
                    model: [{ id: "light", name: I18n.tr("Light") }, { id: "dark", name: I18n.tr("Dark") }, { id: "auto", name: I18n.tr("Auto") }]
                    delegate: Column {
                        id: opt
                        required property var modelData
                        readonly property bool on: Settings.appearance === modelData.id
                        spacing: 5
                        Rectangle {
                            width: 88; height: 58; radius: 8
                            color: "transparent"
                            border.width: opt.on ? 2 : 1
                            border.color: opt.on ? Pal.accent : Pal.separator
                            // a tiny desktop: wallpaper + a window in the chosen appearance
                            Rectangle {
                                anchors.fill: parent; anchors.margins: 3; radius: 6; clip: true
                                gradient: Gradient {
                                    GradientStop { position: 0; color: "#5ea6d8" }
                                    GradientStop { position: 1; color: "#3a8a6a" }
                                }
                                Rectangle {   // light half
                                    visible: opt.modelData.id !== "dark"
                                    x: 16; y: 14; width: opt.modelData.id === "auto" ? 26 : 52; height: 30; radius: 4
                                    color: "#f4f2ee"
                                    Row { spacing: 3; x: 4; y: 4
                                        Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; delegate: Rectangle { required property string modelData; width: 4; height: 4; radius: 2; color: modelData } } }
                                }
                                Rectangle {   // dark half
                                    visible: opt.modelData.id !== "light"
                                    x: opt.modelData.id === "auto" ? 42 : 16; y: 14; width: opt.modelData.id === "auto" ? 26 : 52; height: 30; radius: 4
                                    color: "#2a2a2c"
                                    Row { spacing: 3; x: 4; y: 4
                                        Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; delegate: Rectangle { required property string modelData; width: 4; height: 4; radius: 2; color: modelData } } }
                                }
                            }
                            MouseArea { anchors.fill: parent; onClicked: Settings.set("appearance", opt.modelData.id) }
                        }
                        Text { anchors.horizontalCenter: parent.horizontalCenter; text: opt.modelData.name
                               font.family: Pal.font; font.pixelSize: 12; font.weight: opt.on ? Font.DemiBold : Font.Normal
                               color: opt.on ? Pal.text : Pal.dim }
                    }
                }
            }
        }
        SettingRow {
            title: I18n.tr("Accent color")
            Row {
                spacing: 9
                Repeater {
                    model: ["blue", "purple", "pink", "red", "orange", "yellow", "green", "graphite"]
                    delegate: Rectangle {
                        id: dot
                        required property string modelData
                        readonly property bool on: Settings.accent === modelData
                        width: 18; height: 18; radius: 9
                        color: Pal.accents[modelData]
                        border.width: 2
                        border.color: on ? Pal.text : "transparent"
                        Rectangle { visible: dot.on; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "#ffffff" }
                        MouseArea { anchors.fill: parent; onClicked: Settings.set("accent", dot.modelData) }
                    }
                }
            }
        }
        SettingRow {
            title: I18n.tr("Cursor")
            subtitle: I18n.tr("The original macOS pointer, or the Astrax one.")
            Row {
                spacing: 8
                Repeater {
                    model: [{ id: "apple", name: I18n.tr("Apple"), img: "cursor-apple.png" }, { id: "astrax", name: I18n.tr("Astrax"), img: "cursor-astrax.png" }]
                    delegate: Rectangle {
                        id: cur
                        required property var modelData
                        readonly property bool on: Settings.cursorTheme === modelData.id
                        width: 78; height: 30; radius: 8
                        color: on ? Qt.rgba(Pal.accent.r, Pal.accent.g, Pal.accent.b, 0.16) : "transparent"
                        border.width: on ? 2 : 1
                        border.color: on ? Pal.accent : Pal.separator
                        Row {
                            anchors.centerIn: parent; spacing: 6
                            Image { anchors.verticalCenter: parent.verticalCenter; width: 14; height: 18; source: Qt.resolvedUrl("../../assets/" + cur.modelData.img); sourceSize: Qt.size(28, 36); fillMode: Image.PreserveAspectFit }
                            Text { anchors.verticalCenter: parent.verticalCenter; text: cur.modelData.name; font.family: Pal.font; font.pixelSize: 12
                                   font.weight: cur.on ? Font.DemiBold : Font.Normal; color: cur.on ? Pal.text : Pal.dim }
                        }
                        MouseArea { anchors.fill: parent; onClicked: pane.setCursor(cur.modelData.id) }
                    }
                }
            }
        }
        SettingRow {
            visible: Settings.cursorTheme === "apple"
            height: visible ? implicitHeight : 0
            title: I18n.tr("Advanced settings")
            subtitle: pane.cursorAdvanced ? I18n.tr("Choose which pointers keep their own image. At least one stays on.") : ""
            clickable: true
            onActivated: pane.cursorAdvanced = !pane.cursorAdvanced
            Text { text: pane.cursorAdvanced ? "\u2304" : "\u203a"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 16 }
        }
        Repeater {
            model: [{ id: "arrow", name: "Arrow" }, { id: "hand", name: "Hand (links)" }, { id: "text", name: "Text (I-beam)" },
                    { id: "grab", name: "Grab and move" }, { id: "resize", name: "Resize" }, { id: "crosshair", name: "Crosshair" },
                    { id: "wait", name: "Busy" }, { id: "help", name: "Help" }, { id: "forbidden", name: "Not allowed" },
                    { id: "dnd", name: "Copy and alias" }, { id: "zoom", name: "Zoom" }, { id: "pencil", name: "Pencil" }]
            delegate: SettingRow {
                id: shapeRow
                required property var modelData
                visible: Settings.cursorTheme === "apple" && pane.cursorAdvanced
                height: visible ? implicitHeight : 0
                title: "      " + I18n.tr(modelData.name)
                Toggle { checked: Settings.cursorShapeOn(shapeRow.modelData.id); onToggled: v => pane.toggleShape(shapeRow.modelData.id, v) }
            }
        }
        SettingRow {
            title: I18n.tr("Liquid Glass menus")
            subtitle: I18n.tr("Menus and popups refract what is behind them. Off: the frosted blur.")
            Toggle { checked: Settings.liquidGlassMenus; onToggled: v => Settings.set("liquidGlass.menus", v) }
        }
        SettingRow {
            title: I18n.tr("MacShell menu glass")
            subtitle: I18n.tr("The menus use MacShell's glass: blurred backdrop, refraction, edge light. Off: the other Liquid Glass.")
            visible: Settings.liquidGlassMenus
            height: visible ? implicitHeight : 0
            Toggle { checked: Settings.macGlassMenus; onToggled: v => Settings.set("liquidGlass.macMenus", v) }
        }
        SettingRow {
            title: I18n.tr("Liquid Glass")
            subtitle: I18n.tr("Clear shows more of what is behind; Tinted adds a frosted tone.")
            Row {
                spacing: 10
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Clear"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
                Slider {
                    anchors.verticalCenter: parent.verticalCenter
                    value: Settings.liquidGlassTint / 100
                    onMoved: v => Settings.set("liquidGlass.tint", Math.round(v * 100))
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Tinted"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
            }
        }
        SettingRow {
            title: I18n.tr("Windows")
            subtitle: I18n.tr("How see-through the iShell apps are. Left is clear, right is solid.")
        }
        SettingRow {
            title: "      " + I18n.tr("Active window")
            Row {
                spacing: 10
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Clear"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
                Slider {
                    anchors.verticalCenter: parent.verticalCenter
                    value: (Settings.windowsActive - 30) / 70
                    onMoved: v => pane.setWindows(Math.round(30 + v * 70), Settings.windowsInactive)
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Solid"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
            }
        }
        SettingRow {
            title: "      " + I18n.tr("Inactive window")
            Row {
                spacing: 10
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Clear"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
                Slider {
                    anchors.verticalCenter: parent.verticalCenter
                    value: (Settings.windowsInactive - 30) / 70
                    onMoved: v => pane.setWindows(Settings.windowsActive, Math.round(30 + v * 70))
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: I18n.tr("Solid"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
            }
        }
        SettingRow {
            title: "      " + I18n.tr("Reset windows")
            subtitle: I18n.tr("Back to 95 % active and 85 % inactive.")
            separator: false
            clickable: true
            onActivated: pane.setWindows(95, 85)
            Text { text: "\u21ba"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 16 }
        }
    }
}
