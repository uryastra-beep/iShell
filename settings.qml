//@ pragma AppId com.ishell.settings
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Layouts
import "apps/settings"

// iShell System Settings, as its own app:  qs -p ~/Claude/iShell/settings.qml
// (the desktop entry "System Settings" starts it). Writes ~/.config/ishell/settings.json.
ShellRoot {
    id: app

    // groups like System Settings; a section only exists once it does something
    readonly property var groups: [
        [ { id: "network", name: I18n.tr("Network"), glyph: "\u{f05a9}", bg: "#0a84ff",
            tabs: [ { id: "wifi", name: I18n.tr("Wi-Fi") }, { id: "bluetooth", name: I18n.tr("Bluetooth") }, { id: "network", name: I18n.tr("Ethernet & VPN") } ] } ],
        [ { id: "notifications", name: I18n.tr("Notifications"), glyph: "\u{f009a}", bg: "#ff3b30" },
          { id: "sound", name: I18n.tr("Sound"), glyph: "\u{f057e}", bg: "#ff375f" },
          { id: "battery", name: I18n.tr("Battery"), glyph: "\u{f0079}", bg: "#30d158" },
          { id: "displays", name: I18n.tr("Displays"), glyph: "\u{f0379}", bg: "#0a84ff" },
          { id: "keyboard", name: I18n.tr("Keyboard"), glyph: "\u{f030c}", bg: "#8e8e93" } ],
        // Wellbeing: its own group, like Focus / Screen Time in System Settings
        [ { id: "screentime", name: I18n.tr("Screen Time"), image: "assets/screentime/icon.png", bg: "transparent" } ],
        [ { id: "dock", name: I18n.tr("Desktop & Dock"), glyph: "\u{f056e}", bg: "#0a84ff",
            tabs: [ { id: "dock", name: I18n.tr("Dock") }, { id: "island", name: I18n.tr("Dynamic Island") }, { id: "control", name: I18n.tr("Control Center") } ] },
          { id: "plugins", name: I18n.tr("Plugins"), glyph: "\uf12e", bg: "#bf5af2" } ],
        [ { id: "appearance", name: I18n.tr("Appearance"), glyph: "\uf042", bg: "#1c1c1e",
            tabs: [ { id: "appearance", name: I18n.tr("Appearance") }, { id: "wallpaper", name: I18n.tr("Wallpaper") }, { id: "motion", name: I18n.tr("Blur motion") } ] },
          { id: "general", name: I18n.tr("General"), glyph: "\u{f0493}", bg: "#8e8e93",
            tabs: [ { id: "general", name: I18n.tr("General") }, { id: "language", name: I18n.tr("Language & Region") }, { id: "about", name: I18n.tr("About") } ] } ]
    ]
    readonly property var sections: groups.reduce((all, g) => all.concat(g), [])
    // sub-pages: a section with "tabs" shows a tab strip; any old pane id (wifi, wallpaper, about...) still works in ISHELL_PANE
    function sectionOf(id) { for (const s of sections) { if (s.id === id) return s.id; if (s.tabs) for (const t of s.tabs) if (t.id === id) return s.id; } return id; }
    property string current: sectionOf(Quickshell.env("ISHELL_PANE") || "wifi")   // ISHELL_PANE=sound qs -p settings.qml opens that section
    property string tab: Quickshell.env("ISHELL_PANE") || "wifi"
    onCurrentChanged: { const s = sections.find(x => x.id === current); if (s && s.tabs && !s.tabs.some(t => t.id === tab)) tab = s.tabs[0].id; else if (s && !s.tabs) tab = current; }
    readonly property var curTabs: { const s = sections.find(x => x.id === current); return s && s.tabs ? s.tabs : []; }
    property string query: ""
    readonly property var shownGroups: groups.map(g => g.filter(s => query === "" || s.name.toLowerCase().indexOf(query.toLowerCase()) >= 0 || (s.tabs && s.tabs.some(t => t.name.toLowerCase().indexOf(query.toLowerCase()) >= 0)))).filter(g => g.length > 0)
    readonly property string title: { if (current === "account") return "Apple Account"; for (const s of sections) if (s.id === current) return s.name; return ""; }

    // float + centre + size the window (runtime Hyprland rule, nothing persistent)
    Process {
        id: rule
        command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.ishell.settings)$\" }, float = true, center = true, size = { 900, 620 } })"]
    }
    Component.onCompleted: if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE")) rule.running = true

    FloatingWindow {
        title: I18n.tr("System Settings")
        implicitWidth: 900; implicitHeight: 620
        color: Pal.content
        visible: true
        // closing the window (red button, or the compositor) ends the app; otherwise the process lingers
        // without a window and opens it again on the next reload
        onClosed: Qt.quit()

        Row {
            anchors.fill: parent

            // ---------------------------------------------------------------- sidebar
            Rectangle {
                width: 240; height: parent.height
                color: Pal.sidebar

                Rectangle {   // search
                    x: 12; y: 14; width: parent.width - 24; height: 28; radius: 8
                    color: Pal.field
                    Text { x: 9; anchors.verticalCenter: parent.verticalCenter; text: "\u{f0349}"; color: Pal.dim; font.family: Theme.iconFont; font.pixelSize: 13 }
                    TextInput {
                        id: search
                        anchors { left: parent.left; leftMargin: 28; right: parent.right; rightMargin: 8; verticalCenter: parent.verticalCenter }
                        color: Pal.text; font.family: Pal.font; font.pixelSize: 13
                        selectionColor: Pal.accent
                        onTextChanged: app.query = text
                        Text { visible: !search.text; text: I18n.tr("Search"); color: Pal.dim; font: search.font }
                    }
                }

                Item {   // Apple Account row (name, "Apple Account"); only with account data in the settings
                    id: acct
                    visible: Settings.accountName !== "" && app.query === ""
                    x: 12; y: 52; width: parent.width - 24; height: 52
                    Rectangle { anchors.fill: parent; radius: 10; color: Pal.accent; visible: app.current === "account" }
                    Rectangle {
                        id: av
                        x: 8; anchors.verticalCenter: parent.verticalCenter; width: 40; height: 40; radius: 20
                        color: Settings.accountPhoto !== "" ? "transparent" : Pal.field
                        Image { anchors.fill: parent; visible: Settings.accountPhoto !== ""; asynchronous: true
                                smooth: true; mipmap: true; antialiasing: true; sourceSize: Qt.size(160, 160)
                                source: Settings.accountPhoto !== "" ? "file://" + Settings.accountPhoto : ""; fillMode: Image.PreserveAspectCrop }
                        Text { anchors.centerIn: parent; visible: Settings.accountPhoto === ""
                               text: Settings.accountName.charAt(0).toUpperCase(); color: Pal.dim
                               font.family: Pal.font; font.pixelSize: 18; font.weight: Font.Medium }
                    }
                    Column {
                        anchors { left: av.right; leftMargin: 10; right: parent.right; verticalCenter: parent.verticalCenter }
                        Text { width: parent.width; text: Settings.accountName; elide: Text.ElideRight
                               color: app.current === "account" ? "#ffffff" : Pal.text; font.family: Pal.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { width: parent.width; text: I18n.tr("Apple Account"); elide: Text.ElideRight
                               color: app.current === "account" ? Qt.rgba(1, 1, 1, 0.8) : Pal.dim; font.family: Pal.font; font.pixelSize: 11 }
                    }
                    MouseArea { anchors.fill: parent; onClicked: app.current = "account" }
                }

                Flickable {
                    x: 12; y: acct.visible ? 112 : 58; width: parent.width - 24; height: parent.height - y - 10
                    contentHeight: groupsCol.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: groupsCol
                        width: parent.width; spacing: 14
                        Repeater {
                            model: app.shownGroups
                            delegate: Column {
                                required property var modelData
                                width: groupsCol.width; spacing: 2
                                Repeater {
                                    model: parent.modelData
                                    delegate: Rectangle {
                                        id: item
                                        required property var modelData
                                        readonly property bool on: app.current === modelData.id
                                        width: groupsCol.width; height: 32; radius: 8
                                        color: on ? Pal.accent : hit.containsMouse ? Pal.hover : "transparent"
                                        Rectangle {
                                            x: 8; anchors.verticalCenter: parent.verticalCenter
                                            width: 22; height: 22; radius: 6; color: item.modelData.bg
                                            Image {
                                                anchors.fill: parent
                                                visible: !!item.modelData.image
                                                source: item.modelData.image ? Qt.resolvedUrl(item.modelData.image) : ""
                                                sourceSize: Qt.size(66, 66)
                                                fillMode: Image.PreserveAspectFit; mipmap: true
                                            }
                                            Text { visible: !item.modelData.image; anchors.centerIn: parent; text: item.modelData.glyph || ""; color: "#ffffff"; font.family: Theme.iconFont; font.pixelSize: 13 }
                                        }
                                        Text { x: 40; anchors.verticalCenter: parent.verticalCenter; text: item.modelData.name
                                               color: item.on ? "#ffffff" : Pal.text; font.family: Pal.font; font.pixelSize: 13 }
                                        MouseArea { id: hit; anchors.fill: parent; hoverEnabled: true; onClicked: app.current = item.modelData.id }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Rectangle { width: 1; height: parent.height; color: Pal.separator }

            // ---------------------------------------------------------------- content
            Item {
                width: parent.width - 241; height: parent.height

                Text {
                    x: 28; y: 16
                    text: app.title; color: Pal.text
                    font.family: Pal.font; font.pixelSize: 17; font.weight: Font.DemiBold
                }
                Row {   // sub-page tabs of merged sections
                    id: tabStrip
                    visible: app.curTabs.length > 0
                    x: 28; y: 52; spacing: 6
                    Repeater {
                        model: app.curTabs
                        delegate: Rectangle {
                            required property var modelData
                            readonly property bool on: app.tab === modelData.id
                            width: lbl.implicitWidth + 24; height: 26; radius: 13
                            color: on ? Pal.accent : tHit.containsMouse ? Pal.hover : Pal.field
                            Text { id: lbl; anchors.centerIn: parent; text: parent.modelData.name; color: parent.on ? "#ffffff" : Pal.text
                                   font.family: Pal.font; font.pixelSize: 12; font.weight: Font.Medium }
                            MouseArea { id: tHit; anchors.fill: parent; hoverEnabled: true; onClicked: app.tab = parent.modelData.id }
                        }
                    }
                }
                Flickable {
                    anchors { fill: parent; topMargin: tabStrip.visible ? 90 : 56; leftMargin: 28; rightMargin: 28; bottomMargin: 20 }
                    contentWidth: width; contentHeight: pane.item ? pane.item.implicitHeight : 0
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    Loader {
                        id: pane
                        width: parent.width
                        sourceComponent: app.paneFor(app.curTabs.length > 0 ? app.tab : app.current)
                    }
                }
            }
        }
    }

    Component { id: cWifi; WifiPane {} }
    Component { id: cBluetooth; BluetoothPane {} }
    Component { id: cSound; SoundPane {} }
    Component { id: cBattery; BatteryPane {} }
    Component { id: cScreenTime; ScreenTimePane {} }
    Component { id: cAbout; AboutPane {} }
    Component { id: cAppearance; AppearancePane {} }
    Component { id: cControl; ControlCenterPane {} }
    Component { id: cWallpaper; WallpaperPane {} }
    Component { id: cLanguage; LanguagePane {} }
    Component { id: cDock; DockPane {} }
    Component { id: cIsland; IslandPane {} }
    Component { id: cMotion; MotionPane {} }
    Component { id: cNotifications; NotificationsPane {} }
    Component { id: cPlugins; PluginsPane {} }
    Component { id: cDisplays; DisplaysPane {} }
    Component { id: cKeyboard; KeyboardPane {} }
    Component { id: cNetwork; NetworkPane {} }
    Component { id: cGeneral; GeneralPane {} }
    Component { id: cAccount; AccountPane {} }
    function paneFor(id) {
        return ({ wifi: cWifi, bluetooth: cBluetooth, sound: cSound, battery: cBattery, screentime: cScreenTime, about: cAbout,
                  appearance: cAppearance, control: cControl, wallpaper: cWallpaper, language: cLanguage, dock: cDock, island: cIsland, motion: cMotion, notifications: cNotifications, plugins: cPlugins, displays: cDisplays, keyboard: cKeyboard, network: cNetwork, general: cGeneral, account: cAccount })[id] || cAbout;
    }
}
