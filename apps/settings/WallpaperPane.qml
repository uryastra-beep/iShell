import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import "../../"
import "../../components"
import "../../components/Wallpapers.js" as Wallpapers

// Wallpaper: pick a built-in one, any picture or any video from a folder. iShell draws it (modules/Wallpaper.qml).
ColumnLayout {
    id: pane
    spacing: 12

    readonly property string source: Settings.wallpaperSource
    readonly property string currentName: {
        if (source === "") return I18n.tr("None (iShell draws no wallpaper)");
        if (source.indexOf("builtin:") === 0) { const b = Wallpapers.find(source.substring(8)); return b ? I18n.tr(b.name) : source; }
        if (source.indexOf("plugin:") === 0) { const l = PluginList.wallpaperFor(source); return l ? l.pluginName + " \u00b7 " + l.name : source; }
        return source.substring(source.lastIndexOf("/") + 1);
    }

    readonly property var builtinDef: source.indexOf("builtin:") === 0 ? Wallpapers.find(source.substring(8)) : null
    readonly property var liveDef: source.indexOf("plugin:") === 0 ? PluginList.wallpaperFor(source) : null
    readonly property string previewPath: liveDef ? liveDef.path : builtinDef && builtinDef.file
        ? Quickshell.shellPath("assets/wallpapers/" + builtinDef.file) : source

    component Tile: Item {
        id: tile
        property string label: ""
        property bool selected: false
        property string artId: ""
        property string imagePath: ""
        signal picked()
        width: 132; height: 98
        Rectangle {
            id: frame
            width: parent.width; height: 78; radius: 8; clip: true
            color: "transparent"
            border.width: tile.selected ? 3 : 1
            border.color: tile.selected ? Pal.accent : Pal.separator
            GradientArt { anchors.fill: parent; anchors.margins: tile.selected ? 3 : 1; radius: 6; visible: tile.artId !== ""; artId: tile.artId }
            Image {
                anchors.fill: parent; anchors.margins: tile.selected ? 3 : 1
                visible: tile.imagePath !== ""
                source: tile.imagePath !== "" ? "file://" + tile.imagePath : ""
                asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 264
            }
        }
        Text { y: 82; width: parent.width; text: tile.label; elide: Text.ElideMiddle; horizontalAlignment: Text.AlignHCenter
               color: tile.selected ? Pal.text : Pal.dim; font.family: Pal.font; font.pixelSize: 11 }
        MouseArea { anchors.fill: parent; onClicked: tile.picked() }
    }

    readonly property string videoFolder: Settings.wallpaperVideoFolder !== "" ? Settings.wallpaperVideoFolder
        : (SrpSettings.data.wallpaperDir || Settings.wallpaperFolder)
    readonly property string thumbDir: Quickshell.env("HOME") + "/.cache/ishell/video-thumbs"

    component VideoTile: Tile {
        id: vt
        property string videoPath: ""
        property bool ready: false
        readonly property string thumb: pane.thumbDir + "/" + videoPath.substring(videoPath.lastIndexOf("/") + 1) + ".jpg"
        imagePath: ready ? thumb : ""
        Process {
            running: vt.videoPath !== ""
            command: ["sh", "-c", "[ -s \"$2\" ] || { mkdir -p \"$(dirname \"$2\")\"; ffmpeg -y -loglevel error -ss 0.5 -i \"$1\" -frames:v 1 -vf scale=264:-1 \"$2\"; }", "sh", vt.videoPath, vt.thumb]
            onExited: vt.ready = true
        }
        Rectangle {     // play badge
            x: 8; y: 52; width: 20; height: 20; radius: 10
            color: Qt.rgba(0, 0, 0, 0.55)
            Text { anchors.centerIn: parent; text: "\u{f040a}"; color: "#ffffff"; font.family: Theme.iconFont; font.pixelSize: 12 }
        }
    }

    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Current wallpaper")
            subtitle: pane.currentName
            Row {
                spacing: 10
                Rectangle {
                    visible: pane.source !== ""
                    width: 80; height: 46; radius: 6; clip: true; color: "transparent"
                    border.width: 1; border.color: Pal.separator
                    GradientArt { anchors.fill: parent; visible: pane.builtinDef !== null && !pane.builtinDef.file; artId: visible ? pane.source.substring(8) : "lavender" }
                    Image { anchors.fill: parent; visible: pane.previewPath !== "" && (!pane.builtinDef || !!pane.builtinDef.file)
                            source: visible ? "file://" + pane.previewPath : ""; asynchronous: true; fillMode: Image.PreserveAspectCrop; sourceSize.width: 160 }
                }
                PushButton { anchors.verticalCenter: parent.verticalCenter; visible: pane.source !== ""; text: I18n.tr("Remove")
                             onClicked: Settings.set("wallpaper.source", "") }
            }
        }
        SettingRow {
            title: I18n.tr("Fit")
            separator: false
            Select {
                options: [{ value: "fill", label: I18n.tr("Fill Screen") }, { value: "fit", label: I18n.tr("Fit to Screen") }, { value: "center", label: I18n.tr("Center") }]
                value: Settings.wallpaperFit
                onPicked: v => Settings.set("wallpaper.fit", v)
            }
        }
    }

    Text { text: I18n.tr("Built-in"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        Item {
            width: parent.width; implicitHeight: builtinFlow.implicitHeight + 24
            Flow {
                id: builtinFlow
                x: 14; y: 12; width: parent.width - 28; spacing: 12
                Repeater {
                    model: Wallpapers.builtin
                    delegate: Tile {
                        required property var modelData
                        artId: modelData.file ? "" : modelData.id; label: I18n.tr(modelData.name)
                        imagePath: modelData.file ? Quickshell.shellPath("assets/wallpapers/" + modelData.file) : ""
                        selected: pane.source === "builtin:" + modelData.id
                        onPicked: Settings.set("wallpaper.source", "builtin:" + modelData.id)
                    }
                }
                Repeater {
                    model: Wallpapers.photos
                    delegate: Tile {
                        required property var modelData
                        readonly property string path: Quickshell.shellPath("assets/wallpapers/" + modelData.file)
                        imagePath: path; label: modelData.name
                        selected: pane.source === path
                        onPicked: Settings.set("wallpaper.source", path)
                    }
                }
            }
        }
    }

    // wallpapers brought by plugins that are turned on (plugin.json "wallpapers"); the section is hidden when there are none
    Text { visible: PluginList.wallpapers.length > 0; text: I18n.tr("Plugin"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        visible: PluginList.wallpapers.length > 0
        Layout.fillWidth: true
        Item {
            width: parent.width; implicitHeight: pluginFlow.implicitHeight + 24
            Flow {
                id: pluginFlow
                x: 14; y: 12; width: parent.width - 28; spacing: 12
                Repeater {
                    model: PluginList.wallpapers
                    delegate: Tile {
                        required property var modelData
                        imagePath: modelData.path; label: modelData.pluginName + " \u00b7 " + modelData.name
                        selected: pane.source === modelData.source
                        onPicked: Settings.set("wallpaper.source", modelData.source)
                    }
                }
            }
        }
    }

    Text { text: I18n.tr("Pictures"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Folder")
            subtitle: I18n.tr("Pictures in this folder are listed below.")
            Rectangle {
                width: 270; height: 24; radius: 6; color: Pal.field
                TextInput {
                    id: folderField
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    verticalAlignment: TextInput.AlignVCenter
                    text: Settings.wallpaperFolder
                    color: Pal.text; font.family: Pal.font; font.pixelSize: 12; clip: true
                    selectionColor: Pal.accent
                    onAccepted: Settings.set("wallpaper.folder", text)
                    onActiveFocusChanged: if (!activeFocus && text !== Settings.wallpaperFolder) Settings.set("wallpaper.folder", text)
                }
            }
        }
        Item {
            width: parent.width; implicitHeight: Math.max(60, picsFlow.implicitHeight + 24)
            FolderListModel {
                id: pics
                folder: "file://" + Settings.wallpaperFolder
                nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"]
                showDirs: false
                sortField: FolderListModel.Name
            }
            Text { visible: pics.count === 0; anchors.centerIn: parent; text: I18n.tr("No pictures in this folder"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
            Flow {
                id: picsFlow
                x: 14; y: 12; width: parent.width - 28; spacing: 12
                Repeater {
                    model: pics
                    delegate: Tile {
                        required property string filePath
                        required property string fileName
                        imagePath: filePath; label: fileName
                        selected: pane.source === filePath
                        onPicked: Settings.set("wallpaper.source", filePath)
                    }
                }
            }
        }
    }

    Text { text: I18n.tr("Videos"); color: Pal.text; font.family: Pal.font; font.pixelSize: 15; font.weight: Font.DemiBold }
    Card {
        Layout.fillWidth: true
        SettingRow {
            title: I18n.tr("Folder")
            subtitle: I18n.tr("Videos in this folder are listed below.")
            Rectangle {
                width: 270; height: 24; radius: 6; color: Pal.field
                TextInput {
                    anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                    verticalAlignment: TextInput.AlignVCenter
                    text: pane.videoFolder
                    color: Pal.text; font.family: Pal.font; font.pixelSize: 12; clip: true
                    selectionColor: Pal.accent
                    onAccepted: Settings.set("wallpaper.videoFolder", text)
                    onActiveFocusChanged: if (!activeFocus && text !== pane.videoFolder) Settings.set("wallpaper.videoFolder", text)
                }
            }
        }
        SettingRow {
            title: I18n.tr("Play sound")
            Toggle { checked: Settings.wallpaperVideoAudio; onToggled: v => Settings.set("wallpaper.videoAudio", v) }
        }
        SettingRow {
            title: I18n.tr("Pause when windows cover the desktop")
            subtitle: I18n.tr("Saves battery and GPU; the video resumes on an empty workspace.")
            Toggle { checked: Settings.wallpaperPauseCovered; onToggled: v => Settings.set("wallpaper.pauseCovered", v) }
        }
        Item {
            width: parent.width; implicitHeight: Math.max(60, vidsFlow.implicitHeight + 24)
            FolderListModel {
                id: vids
                folder: "file://" + pane.videoFolder
                nameFilters: ["*.mp4", "*.mkv", "*.mov", "*.webm", "*.MP4", "*.MKV", "*.MOV", "*.WEBM"]
                showDirs: false
                sortField: FolderListModel.Name
            }
            Text { visible: vids.count === 0; anchors.centerIn: parent; text: I18n.tr("No videos in this folder"); color: Pal.dim; font.family: Pal.font; font.pixelSize: 12 }
            Flow {
                id: vidsFlow
                x: 14; y: 12; width: parent.width - 28; spacing: 12
                Repeater {
                    model: vids
                    delegate: VideoTile {
                        required property string filePath
                        required property string fileName
                        videoPath: filePath; label: fileName
                        selected: pane.source === filePath
                        onPicked: Settings.set("wallpaper.source", filePath)
                    }
                }
            }
        }
    }
}
