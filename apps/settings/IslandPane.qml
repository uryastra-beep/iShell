import "../../desktop/quickshell/ishell-island/MusicFilter.js" as MusicFilter
import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../"

// Dynamic Island: the options of ishell-island, "island" in ~/.config/ishell/desktop.json.
ColumnLayout {
    id: pane
    property bool musicAdvanced: false
    readonly property bool macOriginal: SrpSettings.get("island", "layoutMode", "normal") === "macos-original"
    readonly property var musicTranslations: ({
        "Mode": "Modo",
        "Normal keeps your custom shape and position. Mac OS - original uses the floating Dynamic Island of the MacBook Pro with PROLED XDR.": "Normal conserva tu forma y posición. Mac OS - original usa la Dynamic Island flotante de la MacBook Pro con PROLED XDR.",
        "PROLED reference: approximately 58 × 31 points at rest, 33 points tall with music, and 286 × 152.5 points for the expanded player without lyrics.": "Referencia PROLED: unos 58 × 31 puntos en reposo, 33 puntos de alto con música y 286 × 152,5 puntos para el reproductor abierto sin letras.",
        "Add": "Añadir",
        "Add website": "Añadir sitio",
        "Add application": "Añadir aplicación",
        "Extra website": "Sitio extra",
        "Extra application": "Aplicación extra",
        "Choose which music players can appear in the island.": "Elige qué reproductores de música pueden aparecer en la isla.",
        "Enter a domain, such as music.example.com.": "Introduce un dominio, como music.example.com.",
        "Enter a music app name or desktop ID, not a browser.": "Introduce el nombre o ID de una app de música, no un navegador.",
        "This player is already allowed.": "Este reproductor ya está permitido.",
        "Spotify, YouTube Music, Tidal, Deezer and other music players are included. Regular YouTube and other video sites stay hidden.": "Spotify, YouTube Music, Tidal, Deezer y otros reproductores de música están incluidos. YouTube normal y otros sitios de video quedan ocultos.",
        "Extra websites": "Sitios extra",
        "Extra applications": "Aplicaciones extra",
        "Allow a domain and its subdomains. Add music.youtube.com for YouTube Music, not youtube.com.": "Permite un dominio y sus subdominios. Para YouTube Music, añade music.youtube.com, no youtube.com.",
        "Use the music app name or desktop ID. Browsers are filtered by website.": "Usa el nombre o ID de la app de música. Los navegadores se filtran por sitio.",
        "If the browser does not share the track URL, the island cannot identify the website and keeps it hidden.": "Si el navegador no comparte la URL de la canción, la isla no puede identificar el sitio y lo mantiene oculto.",

    })
    function tr(text) { return I18n.es && musicTranslations[text] !== undefined ? musicTranslations[text] : I18n.tr(text); }
    spacing: 12

    component Heading: Text { color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }

    component MusicEntries: Column {
        id: editor
        property string configKey
        objectName: configKey
        property bool sites: false
        property string errorText: ""
        readonly property var values: MusicFilter.entries(SrpSettings.get("island", configKey, []))
        width: parent.width
        spacing: 8

        function addEntry() {
            const entry = sites ? MusicFilter.siteHost(field.text) : MusicFilter.appId(field.text);
            if (!entry || (!sites && (!/^[a-z0-9][a-z0-9 ._-]{0,119}$/.test(entry) || MusicFilter.isBrowser(entry)))) {
                errorText = pane.tr(sites ? "Enter a domain, such as music.example.com." : "Enter a music app name or desktop ID, not a browser.");
                return;
            }
            const builtins = sites ? MusicFilter.defaultSites : MusicFilter.defaultApps;
            if (values.indexOf(entry) >= 0 || builtins.indexOf(entry) >= 0) {
                errorText = pane.tr("This player is already allowed.");
                return;
            }
            SrpSettings.set("island", configKey, values.concat([entry]));
            field.text = "";
            errorText = "";
        }

        Repeater {
            model: editor.values
            delegate: SettingRow {
                required property string modelData
                title: modelData
                separator: false
                PushButton {
                    text: pane.tr("Remove")
                    activeFocusOnTab: true
                    Accessible.name: pane.tr("Remove") + " " + modelData
                    border.color: activeFocus ? Pal.accent : Pal.separator
                    onClicked: SrpSettings.set("island", editor.configKey, editor.values.filter(v => v !== modelData))
                    Keys.onReturnPressed: clicked()
                    Keys.onSpacePressed: clicked()
                }
            }
        }
        RowLayout {
            width: parent.width - 28
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: 8
            Rectangle {
                Layout.fillWidth: true
                height: 30; radius: 6; color: Pal.field
                border.width: 1
                border.color: field.activeFocus ? Pal.accent : Pal.separator
                TextInput {
                    id: field
                    objectName: editor.configKey + "Field"
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    verticalAlignment: TextInput.AlignVCenter
                    color: Pal.text; font.family: Pal.font; font.pixelSize: 12
                    selectionColor: Pal.accent; clip: true; selectByMouse: true
                    activeFocusOnTab: true; maximumLength: 260
                    Accessible.name: pane.tr(editor.sites ? "Extra website" : "Extra application")
                    onAccepted: editor.addEntry()
                    onTextEdited: editor.errorText = ""
                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: !field.text && !field.activeFocus
                        text: editor.sites ? "music.example.com" : "org.example.Music"
                        color: Pal.dim; font: field.font
                    }
                }
            }
            PushButton {
                text: pane.tr("Add"); prominent: true
                activeFocusOnTab: true
                Accessible.name: pane.tr(editor.sites ? "Add website" : "Add application")
                border.width: activeFocus ? 2 : 0
                border.color: Pal.text
                onClicked: editor.addEntry()
                Keys.onReturnPressed: clicked()
                Keys.onSpacePressed: clicked()
            }
        }
        Text {
            width: parent.width - 28; anchors.horizontalCenter: parent.horizontalCenter
            visible: text !== ""; text: editor.errorText
            color: Pal.text; font.family: Pal.font; font.pixelSize: 12; wrapMode: Text.Wrap
            Accessible.role: Accessible.AlertMessage
        }
        Item { width: 1; height: 6 }
    }

    Card {
        Layout.fillWidth: true
        ToggleRow { section: "island"; key: "enabled"; def: true; title: I18n.tr("Dynamic Island") }
        ToggleRow { section: "island"; key: "replacePopups"; def: true; title: I18n.tr("Replace notification popups") }
        ToggleRow { section: "island"; key: "replaceOsd"; def: true; title: I18n.tr("Replace volume and brightness overlay") }
        ToggleRow { section: "island"; key: "showOnAllScreens"; def: true; title: I18n.tr("Show on all displays") }
        ToggleRow { section: "island"; key: "followFocus"; def: true; title: I18n.tr("Follow the focused display") }
        ToggleRow { section: "island"; key: "hideWhenIdle"; def: false; title: I18n.tr("Hide when idle"); separator: false }
    }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: pane.tr("Mode")
            subtitle: pane.tr("Normal keeps your custom shape and position. Mac OS - original uses the floating Dynamic Island of the MacBook Pro with PROLED XDR.")
            separator: pane.macOriginal
            Select {
                options: [{ value: "normal", label: "Normal" }, { value: "macos-original", label: "Mac OS - original" }]
                value: SrpSettings.get("island", "layoutMode", "normal")
                onPicked: v => SrpSettings.set("island", "layoutMode", v)
            }
        }
        SettingRow {
            visible: pane.macOriginal
            height: visible ? implicitHeight : 0
            title: "MacBook Pro · PROLED XDR"
            subtitle: pane.tr("PROLED reference: approximately 58 × 31 points at rest, 33 points tall with music, and 286 × 152.5 points for the expanded player without lyrics.")
            separator: false
        }
    }

    Heading { visible: !pane.macOriginal; text: I18n.tr("Shape") }
    Card {
        visible: !pane.macOriginal
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Style")
            subtitle: I18n.tr("Island floats like a pill; Notch hangs from the top edge of the screen.")
            separator: SrpSettings.get("island", "shape", "island") === "notch"
            Select {
                options: [{ value: "island", label: I18n.tr("Island") }, { value: "notch", label: I18n.tr("Notch") }]
                value: SrpSettings.get("island", "shape", "island")
                onPicked: v => SrpSettings.set("island", "shape", v)
            }
        }
        SliderRow { visible: SrpSettings.get("island", "shape", "island") === "notch"; section: "island"; key: "notchWidth"; def: 200
                    from: 100; to: 460; step: 2; unit: " px"; title: I18n.tr("Notch width") }
        SliderRow { visible: SrpSettings.get("island", "shape", "island") === "notch"; section: "island"; key: "notchHeight"; def: 34
                    from: 24; to: 64; step: 1; unit: " px"; title: I18n.tr("Notch height"); separator: false }
    }

    Heading { text: I18n.tr("Look") }
    Card {
        Layout.fillWidth: true
        ToggleRow { section: "island"; key: "glass"; def: true; title: I18n.tr("Liquid Glass") }
        SliderRow { section: "island"; key: "glassOpacity"; def: 55; unit: "%"; title: I18n.tr("Glass opacity") }
        SliderRow { section: "island"; key: "glassRefraction"; def: 60; unit: "%"; title: I18n.tr("Refraction") }
        SliderRow { section: "island"; key: "bounce"; def: 60; unit: "%"; title: I18n.tr("Bounce"); separator: false }
    }

    Heading { text: I18n.tr("Position") }
    Card {
        Layout.fillWidth: true
        SliderRow { section: "island"; key: "posX"; def: 50; unit: "%"; title: I18n.tr("Horizontal") }
        SliderRow { section: "island"; key: "posY"; def: 0; unit: "%"; title: I18n.tr("Vertical") }
        SliderRow { section: "island"; key: "topMargin"; def: pane.macOriginal ? 6 : 4; from: 0; to: 40; unit: " px"; title: I18n.tr("Edge margin"); separator: false }
    }

    Heading { text: I18n.tr("What it shows") }
    Card {
        Layout.fillWidth: true
        ToggleRow { section: "island"; key: "showNotifications"; def: true; title: I18n.tr("Notifications") }
        SliderRow { section: "island"; key: "notifSeconds"; def: 5; from: 2; to: 15; unit: " s"; title: I18n.tr("Notification duration") }
        ToggleRow { section: "island"; key: "showMusic"; def: true; title: I18n.tr("Music") }
        ToggleRow { section: "island"; key: "showLyrics"; def: true; title: I18n.tr("Lyrics") }
        ToggleRow { section: "island"; key: "showVolume"; def: true; title: I18n.tr("Volume") }
        ToggleRow { section: "island"; key: "showMic"; def: true; title: I18n.tr("Microphone") }
        ToggleRow { section: "island"; key: "showBrightness"; def: true; title: I18n.tr("Brightness") }
        ToggleRow { section: "island"; key: "showLocks"; def: true; title: I18n.tr("Caps Lock and Num Lock") }
        ToggleRow { section: "island"; key: "showAirplane"; def: true; title: I18n.tr("Airplane mode") }
        ToggleRow { section: "island"; key: "showCharging"; def: true; title: I18n.tr("Charger") }
        ToggleRow { section: "island"; key: "showBluetooth"; def: true; title: I18n.tr("Bluetooth devices") }
        ToggleRow { section: "island"; key: "showUsb"; def: true; title: I18n.tr("USB devices") }
        ToggleRow { section: "island"; key: "showClipboard"; def: true; title: I18n.tr("Clipboard") }
        ToggleRow { section: "island"; key: "showFiles"; def: true; title: I18n.tr("File changes"); separator: false }
    }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: pane.tr("Advanced settings")
            subtitle: pane.tr("Choose which music players can appear in the island.")
            clickable: true
            activeFocusOnTab: true
            Accessible.name: title
            Accessible.role: Accessible.Button
            onActivated: pane.musicAdvanced = !pane.musicAdvanced
            Keys.onReturnPressed: activated()
            Keys.onSpacePressed: activated()
            Text { text: pane.musicAdvanced ? "\u2304" : "\u203a"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 16 }
            separator: pane.musicAdvanced
        }
        Item {
            width: parent.width
            height: pane.musicAdvanced ? advancedContent.implicitHeight : 0
            clip: true
            enabled: pane.musicAdvanced
            Behavior on height { NumberAnimation { duration: Quickshell.env("ISHELL_REDUCED_MOTION") === "1" ? 0 : 180; easing.type: Easing.OutCubic } }
            Column {
                id: advancedContent
                width: parent.width
                spacing: 8
                Text {
                    width: parent.width - 28; anchors.horizontalCenter: parent.horizontalCenter
                    text: pane.tr("Spotify, YouTube Music, Tidal, Deezer and other music players are included. Regular YouTube and other video sites stay hidden.")
                    color: Pal.dim; font.family: Pal.font; font.pixelSize: 12; wrapMode: Text.Wrap
                }
                SettingRow { title: pane.tr("Extra websites"); subtitle: pane.tr("Allow a domain and its subdomains. Add music.youtube.com for YouTube Music, not youtube.com."); separator: false }
                MusicEntries { configKey: "musicExtraSites"; sites: true }
                SettingRow { title: pane.tr("Extra applications"); subtitle: pane.tr("Use the music app name or desktop ID. Browsers are filtered by website."); separator: false }
                MusicEntries { configKey: "musicExtraApps" }
                Text {
                    width: parent.width - 28; anchors.horizontalCenter: parent.horizontalCenter
                    text: pane.tr("If the browser does not share the track URL, the island cannot identify the website and keeps it hidden.")
                    color: Pal.dim; font.family: Pal.font; font.pixelSize: 12; wrapMode: Text.Wrap
                }
                Item { width: 1; height: 8 }
            }
        }
    }

    Heading { visible: !pane.macOriginal; text: I18n.tr("Idle strip") }
    Text { visible: !pane.macOriginal; Layout.fillWidth: true; text: I18n.tr("What the island shows at rest, in this order. Hide when idle turns it off."); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12; wrapMode: Text.Wrap }
    Card {
        visible: !pane.macOriginal
        Layout.fillWidth: true
        OrderedWidgets {
            width: parent.width
            section: "island"; key: "idleWidgets"
            defaults: ["pcBattery", "clock"]
            catalog: [
                { key: "clock", title: I18n.tr("Clock") }, { key: "pcBattery", title: I18n.tr("PC battery") },
                { key: "batteries", title: I18n.tr("Device batteries") }, { key: "wifi", title: "Wi-Fi" },
                { key: "bluetooth", title: "Bluetooth" }, { key: "vpn", title: "VPN" },
                { key: "weather", title: I18n.tr("Weather") }, { key: "apps", title: I18n.tr("Apps") },
                { key: "privacy", title: I18n.tr("Privacy dots (mic, camera, screen)") }
            ]
        }
    }

    Heading { text: I18n.tr("Overview widgets") }
    Text { Layout.fillWidth: true; text: I18n.tr("The panel that opens with Super+C. Choose widgets and arrange them top to bottom."); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12; wrapMode: Text.Wrap }
    Card {
        Layout.fillWidth: true
        OrderedWidgets {
            width: parent.width
            section: "island"; key: "overviewWidgets"
            defaults: ["clock", "batteries", "connections", "screenTime", "system", "files"]
            catalog: [
                { key: "clock", title: I18n.tr("Clock & date") }, { key: "batteries", title: I18n.tr("Device batteries") },
                { key: "connections", title: I18n.tr("Wi-Fi & Bluetooth") }, { key: "screenTime", title: I18n.tr("Screen Time") },
                { key: "system", title: I18n.tr("System & storage") }, { key: "files", title: I18n.tr("Files shortcut") }
            ]
        }
        ToggleRow { section: "island"; key: "trackScreenTime"; def: true; separator: false
                    title: I18n.tr("Track PC Screen Time")
                    subtitle: I18n.tr("Local estimate from now; pauses after 1 minute away; keeps 7 days. Hiding the widget does not stop tracking.") }
    }

    Heading { text: I18n.tr("Ask panel") }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Claude")
            subtitle: I18n.tr("Model for quick questions in the island.")
            Select {
                options: [{ value: "haiku", label: "Haiku" }, { value: "sonnet", label: "Sonnet" }, { value: "opus", label: "Opus" }]
                value: SrpSettings.get("island", "askClaudeModel", "haiku")
                onPicked: v => SrpSettings.set("island", "askClaudeModel", v)
            }
        }
        SettingRow {
            title: I18n.tr("Codex")
            subtitle: I18n.tr("Auto uses Codex's own default.")
            Select {
                options: [{ value: "auto", label: "Auto" }, { value: "gpt-6.1-sol", label: "6.1 Sol" }, { value: "gpt-6.1-terra", label: "6.1 Terra" }, { value: "gpt-6-astra", label: "6 Astra" }, { value: "gpt-6-luna", label: "6 Luna" }]
                value: SrpSettings.get("island", "askCodexModel", "auto")
                onPicked: v => SrpSettings.set("island", "askCodexModel", v)
            }
        }
        SettingRow {
            title: I18n.tr("Claude effort")
            subtitle: I18n.tr("How hard Claude thinks. Auto uses its default.")
            Select {
                options: [{ value: "auto", label: "Auto" }, { value: "low", label: "Low" }, { value: "medium", label: "Medium" }, { value: "high", label: "High" }, { value: "xhigh", label: "XHigh" }]
                value: SrpSettings.get("island", "askClaudeEffort", "auto")
                onPicked: v => SrpSettings.set("island", "askClaudeEffort", v)
            }
        }
        SettingRow {
            title: I18n.tr("Codex effort")
            subtitle: I18n.tr("How hard Codex thinks. Auto uses its default.")
            Select {
                options: [{ value: "auto", label: "Auto" }, { value: "low", label: "Low" }, { value: "medium", label: "Medium" }, { value: "high", label: "High" }, { value: "xhigh", label: "XHigh" }]
                value: SrpSettings.get("island", "askCodexEffort", "auto")
                onPicked: v => SrpSettings.set("island", "askCodexEffort", v)
            }
        }
        ToggleRow { section: "island"; key: "askControl"; def: true; separator: false
                    title: I18n.tr("Let Claude and Codex control the PC")
                    subtitle: I18n.tr("In the Ask panel they can run commands, open apps and edit files on their own, with no confirmation. Off keeps them read-only.") }
    }

    Heading { text: I18n.tr("Watched folders") }
    Card {
        Layout.fillWidth: true
        ToggleRow { section: "island"; key: "fileDirDownloads"; def: true; title: I18n.tr("Downloads") }
        ToggleRow { section: "island"; key: "fileDirDocuments"; def: true; title: I18n.tr("Documents") }
        ToggleRow { section: "island"; key: "fileDirDesktop"; def: true; title: I18n.tr("Desktop") }
        ToggleRow { section: "island"; key: "fileDirPictures"; def: false; title: I18n.tr("Pictures") }
        ToggleRow { section: "island"; key: "fileDirVideos"; def: true; title: I18n.tr("Videos") }
        ToggleRow { section: "island"; key: "fileDirMusic"; def: true; title: I18n.tr("Music"); separator: false }
    }
}
