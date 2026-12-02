import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"
import "../components"
import "../components/Wallpapers.js" as Wallpapers

// iShell's own wallpaper: one background layer per monitor. It only draws something once a
// wallpaper is picked in System Settings > Wallpaper; until then it stays out of the way.
// Pictures, built-in art and videos (mp4 / mkv / mov / webm, looping, muted unless the setting says
// otherwise). A video pauses while windows cover that monitor's workspace, so it costs nothing then.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win
        required property var modelData
        screen: modelData
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "black"
        visible: Settings.wallpaperSource !== ""
        WlrLayershell.namespace: "ishell-wallpaper"
        WlrLayershell.layer: WlrLayer.Background

        readonly property string src: Settings.wallpaperSource

        // The Dock, the island and other Astrax pieces blur "the current wallpaper" and find it in this file
        // (~/.cache/ishell/wallpaper/current_<screen>, a path). iShell owns the wallpaper now, so it writes it.
        FileView { id: wallFeed; path: Quickshell.env("HOME") + "/.cache/ishell/wallpaper/current_" + win.modelData.name }
        function publish() {
            const path = win.isDynamic ? win.dynamicPath : win.isPluginLive ? win.pluginLive.path : (!win.isBuiltin && !win.isPlugin ? win.src : "");
            if (path !== "" && wallFeed.path) wallFeed.setText(path + "\n");
        }
        onSrcChanged: publish()
        Component.onCompleted: publish()
        readonly property bool isBuiltin: src.indexOf("builtin:") === 0
        // a live wallpaper brought by a plugin (plugin.json "wallpapers" with "qml"): source "plugin:<id>:<wallpaper id>"; it only draws while the plugin is on
        readonly property var pluginLive: src.indexOf("plugin:") === 0 ? PluginList.wallpaperFor(src) : null
        readonly property bool isPluginLive: pluginLive !== null
        readonly property bool isDynamic: src === "builtin:golden-gate-dynamic"
        // Publish a real image path for existing Dock/island wallpaper consumers.
        readonly property string dynamicPath: isDynamic ? Quickshell.shellPath("assets/wallpapers/" + Wallpapers.goldenGateState(localMinutes, reducedMotion).current) : ""
        readonly property bool reducedMotion: Quickshell.env("ISHELL_REDUCED_MOTION") === "1"
        property real localMinutes: 0
        function updateTime() {
            const now = new Date();
            localMinutes = now.getHours() * 60 + now.getMinutes() + now.getSeconds() / 60;
        }
        onIsDynamicChanged: if (isDynamic) updateTime()
        onDynamicPathChanged: publish()
        Timer {
            interval: 60000; repeat: true; running: win.isDynamic
            triggeredOnStart: true
            onTriggered: win.updateTime()
        }
        readonly property bool isPlugin: src.indexOf("plugin:") === 0
        readonly property bool isVideo: !isBuiltin && !isPlugin && /\.(mp4|mkv|mov|webm)$/i.test(src)
        readonly property int fill: Settings.wallpaperFit === "fit" ? Image.PreserveAspectFit
                                  : Settings.wallpaperFit === "center" ? Image.Pad : Image.PreserveAspectCrop

        // windows on this monitor's visible workspace cover the wallpaper
        readonly property var monitor: Hyprland.monitorFor(win.screen)
        readonly property bool covered: {
            const ws = monitor ? monitor.activeWorkspace : null;
            return ws !== null && ws !== undefined && ws.toplevels.values.length > 0;
        }

        Item {
            id: wallLayer
            anchors.fill: parent
            GradientArt {
                anchors.fill: parent
                visible: win.isBuiltin && !win.isDynamic
                artId: win.isDynamic ? "lavender" : win.src.substring(8)
            }
            Image {
                anchors.fill: parent
                visible: !win.isBuiltin && !win.isVideo && !win.isPlugin
                source: win.isBuiltin || win.isVideo || win.isPlugin || win.src === "" ? "" : "file://" + win.src
                asynchronous: true
                smooth: true
                // never decode more than the screen needs
                sourceSize.width: win.screen ? win.screen.width * 2 : 0
                fillMode: win.fill
            }

            Loader {
                anchors.fill: parent
                active: win.isDynamic
                sourceComponent: DynamicWallpaper {
                    phase: Wallpapers.goldenGateState(win.localMinutes, win.reducedMotion)
                    imageWidth: win.screen ? win.screen.width * 2 : 0
                    fillMode: win.fill
                }
            }

            Loader {
                anchors.fill: parent
                active: win.isPluginLive && win.visible
                source: win.isPluginLive ? "file://" + win.pluginLive.qml : ""
                onLoaded: if (item && item.screenName !== undefined) item.screenName = win.modelData.name
            }

            Loader {
                anchors.fill: parent
                active: win.isVideo && win.visible
                sourceComponent: Item {
                    MediaPlayer {
                        id: player
                        source: "file://" + win.src
                        loops: MediaPlayer.Infinite
                        videoOutput: out
                        audioOutput: AudioOutput { muted: !Settings.wallpaperVideoAudio; volume: 1.0 }
                        readonly property bool shouldPlay: !(Settings.wallpaperPauseCovered && win.covered)
                        onShouldPlayChanged: shouldPlay ? play() : pause()
                        // always start, then pause once a frame is up: a player that never played shows black
                        onSourceChanged: play()
                        Component.onCompleted: play()
                        onPositionChanged: if (!shouldPlay && position > 150 && playbackState === MediaPlayer.PlayingState) pause()
                    }
                    VideoOutput {
                        id: out
                        anchors.fill: parent
                        fillMode: win.fill === Image.PreserveAspectFit ? VideoOutput.PreserveAspectFit
                                : win.fill === Image.Pad ? VideoOutput.PreserveAspectFit : VideoOutput.PreserveAspectCrop
                    }
                }
            }
        }

        ShaderEffectSource { id: wallTex; sourceItem: wallLayer; live: win.isVideo || win.isDynamic || win.isPluginLive ; visible: false; hideSource: false }

        // right click on the desktop: the macOS context menu; any click elsewhere closes it
        MouseArea {
            id: wallMouse
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property real bx: 0
            property real by: 0
            property bool banding: false
            onPressed: mouse => {
                if (mouse.button === Qt.RightButton) { icons.clearSelection(); menu.openAt(mouse.x, mouse.y); return; }
                menu.close();
                if (!(mouse.modifiers & Qt.ControlModifier)) icons.clearSelection();
                bx = mouse.x; by = mouse.y; banding = true;
            }
            onPositionChanged: mouse => {
                if (banding) icons.selectRect(bx, by, mouse.x, mouse.y, mouse.modifiers & Qt.ControlModifier);
            }
            onReleased: banding = false
        }
        DesktopIcons { id: icons; anchors.fill: parent; onItemMenu: (x, y, paths) => menu.openItem(x, y, paths) }
        // rubber band
        Rectangle {
            visible: wallMouse.banding && wallMouse.pressed
            x: Math.min(wallMouse.bx, wallMouse.mouseX); y: Math.min(wallMouse.by, wallMouse.mouseY)
            width: Math.abs(wallMouse.mouseX - wallMouse.bx); height: Math.abs(wallMouse.mouseY - wallMouse.by)
            color: Qt.rgba(1, 1, 1, 0.12); border.color: Qt.rgba(1, 1, 1, 0.45); border.width: 1
        }
        // The menu lives in its own layer ("ishell-popup": Hyprland blurs everything behind it, see hypr/ishell.lua), so it shows the
        // real desktop through a real blur instead of a copy of the wallpaper. Only the menu's own rectangle takes clicks.
        PanelWindow {
            id: menuWin
            screen: win.modelData
            visible: menu.open
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "ishell-popup"
            WlrLayershell.layer: WlrLayer.Top
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
            mask: Region { x: menu.mx - 8; y: menu.my - 8; width: menu.menuW + 300; height: 560 }
            DesktopMenu { id: menu; anchors.fill: parent; backdrop: null; icons: icons }
        }
    }
}
