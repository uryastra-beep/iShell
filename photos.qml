//@ pragma UseQApplication
//@ pragma AppId com.ishell.photos
import QtQuick
import QtQuick.Controls
import QtQuick.Dialogs
import QtQuick.Effects
import QtQuick.Window
import QtMultimedia
import Quickshell
import Quickshell.Io
import "apps/photos"

ShellRoot {
    id: app
    property var items: []
    property string folder: ""
    property string requested: Quickshell.env("ISHELL_PHOTOS_PATH") || ""
    // ---- picker mode (xdg-desktop-portal FileChooser): PHOTOS_PICK_OUT=<result json file>; set by scripts/ishell-portal.py
    readonly property string pickOut: Quickshell.env("PHOTOS_PICK_OUT") || ""
    readonly property bool picking: pickOut !== ""
    readonly property bool pickMulti: Quickshell.env("PHOTOS_PICK_MULTI") === "1"
    readonly property string pickLabel: Quickshell.env("PHOTOS_PICK_LABEL") || "Choose"
    readonly property string pickKinds: Quickshell.env("PHOTOS_PICK_KINDS") || ""   // "image", "video" or "" for both
    property var pickSet: ({})
    readonly property var pickList: Object.keys(pickSet)
    function pickToggle(path) {
        const s = pickMulti ? Object.assign({}, pickSet) : ({});
        if (pickMulti && s[path]) delete s[path]; else s[path] = true;
        pickSet = s;
    }
    function pickDone(paths) {
        pickWrite.command = ["sh", "-c", "printf '%s' \"$1\" > \"$2\"", "x", JSON.stringify({ paths: paths }), pickOut];
        pickWrite.running = true;
    }
    Process { id: pickWrite; onExited: Qt.quit() }
    property string section: "Library"
        property string query: ""
    property string timeView: "All Photos"
    property string yearFilter: ""
    property string monthFilter: ""
    property string albumPath: ""
    readonly property bool rotated: Math.abs(angle) % 180 !== 0
    readonly property var albums: {
        const found = {}, result = [];
        for (const it of items) {
            const parent = it.path.substring(0, it.path.lastIndexOf("/"));
            if (parent === folder || found[parent]) continue;
            found[parent] = true;
            result.push({path:parent, name:parent.substring(folder.length + 1)});
        }
        return result.sort((a,b) => a.name.localeCompare(b.name));
    }
    property string error: ""
    property string feedback: ""
    property bool viewing: false
    property bool sidebar: true
    property bool infoOpen: false
    property bool editing: false
    property bool fullscreen: false
    property bool controls: true
    property bool reducedMotion: Quickshell.env("ISHELL_REDUCED_MOTION") === "1"
    property int selected: 0
    property real tileSize: 170
    property real zoom: 1
    property int angle: 0
    property var details: ({})
    readonly property string helper: Quickshell.shellPath("scripts/photos-library.py")
    readonly property var shown: items.filter(it => {
        if (albumPath && it.path.substring(0, it.path.lastIndexOf("/")) !== albumPath) return false;
        const date = new Date(it.mtime * 1000);
        if (yearFilter && Qt.formatDateTime(date, "yyyy") !== yearFilter) return false;
        if (monthFilter && Qt.formatDateTime(date, "yyyy-MM") !== monthFilter) return false;
        if (section === "Favorites" && !it.favorite) return false;
        if (section === "Videos" && it.kind !== "video") return false;
        if (section === "Photos" && it.kind !== "image") return false;
        if (picking && pickKinds !== "" && it.kind !== pickKinds) return false;
        if (section === "Screenshots" && !/screenshot|screen shot|captura/i.test(it.name)) return false;
        return !query || it.name.toLowerCase().indexOf(query.toLowerCase()) >= 0;
    })
    readonly property var current: shown.length ? shown[Math.min(selected, shown.length - 1)] : null
    readonly property bool busy: scanner.running
    function urlPath(u) { return decodeURIComponent(String(u).replace(/^file:\/\//, "")); }
    function load(p) {
        scanner.running = false;
        requested = p || "";
        error = ""; viewing = false; selected = 0; infoOpen = false;
        section = "Library"; query = ""; timeView = "All Photos"; albumPath = ""; yearFilter = ""; monthFilter = "";
        scanner.command = ["python3", helper, "scan", requested];
        scanner.running = true;
    }
    function show(i) {
        if (!shown.length) return;
        selected = Math.max(0, Math.min(shown.length - 1, i));
        viewing = true; zoom = 1; angle = 0; controls = true; details = ({});
        if (infoOpen) readInfo();
        film.positionViewAtIndex(selected, ListView.Center);
    }
    function back() { viewing = false; infoOpen = false; zoom = 1; player.stop(); }
    function move(n) { show(selected + n); }
    function choose(s) { section = s; query = ""; selected = 0; albumPath = ""; yearFilter = ""; monthFilter = ""; timeView = "All Photos"; back(); }
    function setTimeView(value) {
        back(); timeView = value; yearFilter = ""; monthFilter = "";
    }
    function chooseAlbum(path) { choose("Album"); albumPath = path; }
    function readInfo() {
        if (!current) return;
        metadata.running = false;
        metadata.command = ["python3", helper, "info", current.path];
        metadata.running = true;
    }
    function action(kind) {
        if (!current || mutation.running) return;
        mutation.command = ["python3", helper, kind, current.path];
        mutation.running = true;
    }
    function favorite() { action("favorite"); }
    function message(s) { feedback = s; feedbackTimer.restart(); }
    function sizeText(n) { return n > 1048576 ? (n / 1048576).toFixed(1) + " MB" : Math.ceil(n / 1024) + " KB"; }
    function timeText(ms) { const s = Math.floor(ms / 1000); return Math.floor(s / 60) + ":" + String(s % 60).padStart(2, "0"); }
    function dateText(it) { return it ? Qt.formatDateTime(new Date(it.mtime * 1000), "MMMM d, yyyy 'at' h:mm AP") : ""; }
    function reveal() { if (current) Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-finder"), current.path.substring(0, current.path.lastIndexOf("/"))]); }
    onShownChanged: { selected = Math.max(0, Math.min(selected, shown.length - 1)); if (!shown.length) back(); }
    IpcHandler { target: "photos"; enabled: !app.picking; function open(path: string): void { app.load(path); } }
    Component.onCompleted: load(requested)
    Timer { id: feedbackTimer; interval: 4000; onTriggered: app.feedback = "" }
    Process {
        id: scanner
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    app.error = j.error || ""; app.items = j.items || []; app.folder = j.folder || "";
                    if (!j.error && !j.selected) {
                        rememberer.command = ["python3", app.helper, "remember", app.folder]; rememberer.running = true;
                    }
                    if (j.selected) { const n = app.shown.findIndex(it => it.path === j.selected); if (n >= 0) app.show(n); }
                } catch (e) { app.error = "Could not read this folder. Choose another folder."; }
            }
        }
    }
    Process { id: rememberer }
    Process {
        id: clipboard
        onExited: code => app.message(code === 0 ? "File copied" : "Could not copy this file.")
    }
    Process {
        id: metadata
        stdout: StdioCollector { onStreamFinished: { try { app.details = JSON.parse(text); } catch (e) { app.details = ({error: "Could not read file information."}); } } }
    }
    Process {
        id: mutation
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    if (j.error) { app.message(j.error); return; }
                    if (j.trashed) { app.items = app.items.filter(it => it.path !== j.trashed); app.message("Moved to Trash"); }
                    else if (j.path) app.items = app.items.map(it => it.path === j.path ? Object.assign({}, it, {favorite: j.favorite}) : it);
                } catch (e) { app.message("Could not complete this action."); }
            }
        }
    }
    FolderDialog { id: folderPicker; title: "Choose a photo folder"; onAccepted: app.load(app.urlPath(selectedFolder)) }
    FileDialog { id: filePicker; title: "Open photo or video"; nameFilters: ["Photos and videos (*.jpg *.jpeg *.png *.webp *.gif *.bmp *.tif *.tiff *.avif *.heic *.heif *.mp4 *.mov *.m4v *.mkv *.webm *.avi)"]; onAccepted: app.load(app.urlPath(selectedFile)) }

    FloatingWindow {
        id: window
        title: Quickshell.env("PHOTOS_PICK_TITLE") || "Photos"
        implicitWidth: 1144; implicitHeight: 756
        minimumSize: Qt.size(680, 420)
        color: PhotoStyle.canvas
        visible: true
        fullscreen: app.fullscreen
        onClosed: Qt.quit()
        Control {
            id: scene
            palette.window: PhotoStyle.canvas
            palette.base: PhotoStyle.inset
            palette.button: PhotoStyle.capsule
            palette.text: PhotoStyle.text
            palette.windowText: PhotoStyle.text
            palette.buttonText: PhotoStyle.text
            palette.highlight: PhotoStyle.accent
            palette.highlightedText: "white"
            anchors.fill: parent
            focus: true
            Component.onCompleted: forceActiveFocus()
            Keys.onPressed: e => {
                if (search.activeFocus || folderInput.activeFocus) return;
                if (e.key === Qt.Key_Escape) { if (app.fullscreen) app.fullscreen = false; else if (app.viewing) app.back(); }
                else if (e.key === Qt.Key_Left) app.viewing ? app.move(-1) : app.selected = Math.max(0, app.selected - 1);
                else if (e.key === Qt.Key_Right) app.viewing ? app.move(1) : app.selected = Math.min(app.shown.length - 1, app.selected + 1);
                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) app.show(app.selected);
                else if (e.key === Qt.Key_Space) { if (!app.viewing) app.show(app.selected); else if (app.current && app.current.kind === "video") player.playbackState === MediaPlayer.PlayingState ? player.pause() : player.play(); else app.controls = !app.controls; }
                else if (e.key === Qt.Key_I && (e.modifiers & Qt.ControlModifier)) { app.infoOpen = !app.infoOpen; if (app.infoOpen) app.readInfo(); }
                else if (e.key === Qt.Key_O && (e.modifiers & Qt.ControlModifier)) filePicker.open();
                else if (e.key === Qt.Key_F && (e.modifiers & Qt.ControlModifier)) search.forceActiveFocus();
                else if (e.key === Qt.Key_Period) app.favorite();
                else if (e.key === Qt.Key_F11) app.fullscreen = !app.fullscreen;
                else if (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal) app.zoom = Math.min(8, app.zoom + 0.25);
                else if (e.key === Qt.Key_Minus) app.zoom = Math.max(1, app.zoom - 0.25);
                else return;
                e.accepted = true;
            }
            Rectangle {
                id: side
                width: app.sidebar && !app.fullscreen ? 228 : 0
                height: parent.height
                color: PhotoStyle.sidebar
                clip: true
                Rectangle { anchors.fill: parent; anchors.margins: 7; radius: 18; color: PhotoStyle.inset; border.color: PhotoStyle.line }
                PhotoButton { x: 181; y: 10; symbol: "photos/sidebar.left"; text: "Hide sidebar"; onClicked: app.sidebar = false }
                Flickable {
                    x: 20; y: 54; width: 196; height: Math.max(60, side.height - 150)
                    contentHeight: navColumn.implicitHeight; clip: true; boundsBehavior: Flickable.StopAtBounds
                    Column {
                    id: navColumn
                    width: 196; spacing: 2
                    Repeater {
                        model: [
                            {name:"Library",icon:"photo.on.rectangle"},
                            {name:"Collections",icon:"photos/rectangle.stack"},
                            {head:"Pinned"},
                            {name:"Favorites",icon:"photos/heart"},
                            {name:"Recently Saved",icon:"photos/arrow.down.to.line"},
                            {name:"Videos",icon:"photos/video"},
                            {name:"Screenshots",icon:"camera.fill"},
                            {name:"Photos",icon:"photo"},
                            {head:"Folders"}
                        ]
                        delegate: Item {
                            id: nav
                            required property var modelData
                            width: 196; height: modelData.head ? 32 : 32
                            Rectangle { anchors.fill: parent; radius: 8; color: app.section === nav.modelData.name ? PhotoStyle.selection : navMouse.containsMouse ? PhotoStyle.hover : "transparent"; visible: !nav.modelData.head }
                            PhotoButton { x: 4; y: 0; width: 28; symbol: nav.modelData.icon || ""; ink: app.section === nav.modelData.name ? PhotoStyle.accent : PhotoStyle.icon; enabled: false; opacity: 1; visible: !nav.modelData.head }
                            Text { x: nav.modelData.head ? 8 : 38; anchors.verticalCenter: parent.verticalCenter; text: nav.modelData.head || nav.modelData.name; color: nav.modelData.head ? PhotoStyle.secondary : app.section === nav.modelData.name ? PhotoStyle.accent : PhotoStyle.text; font.family: Theme.fontFamily; font.pixelSize: nav.modelData.head ? 11 : 13; font.weight: nav.modelData.head ? Font.DemiBold : Font.Normal }
                            MouseArea { id: navMouse; anchors.fill: parent; enabled: !nav.modelData.head; hoverEnabled: true; onClicked: { app.choose(nav.modelData.name); scene.forceActiveFocus(); } }
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.name || modelData.head
                            Accessible.onPressAction: if (modelData.name) app.choose(modelData.name)
                        }
                    }
                    AbstractButton {
                        id: folderRow
                        width: parent.width; height: 32; hoverEnabled: true; activeFocusOnTab: true
                        Accessible.name: "Choose photo folder"
                        ToolTip.visible: hovered
                        ToolTip.delay: 650
                        ToolTip.text: app.folder || "Choose a photo folder"
                        background: Rectangle {
                            radius: 8
                            color: folderRow.down ? PhotoStyle.selection : folderRow.hovered ? PhotoStyle.hover : "transparent"
                            border.width: folderRow.activeFocus ? 2 : 0; border.color: PhotoStyle.accent
                        }
                        contentItem: Item {
                            PhotoButton { x: 4; y: 0; width: 28; symbol: "folder"; ink: PhotoStyle.accent; enabled: false; opacity: 1 }
                            Text {
                                x: 38; width: parent.width - 62; anchors.verticalCenter: parent.verticalCenter
                                text: app.folder ? app.folder.split("/").filter(v => v).pop() : "Choose Folder…"
                                elide: Text.ElideRight; color: PhotoStyle.text; font.family: Theme.fontFamily; font.pixelSize: 13
                            }
                            PhotoButton { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; width: 22; symbol: "chevron.up.chevron.down"; ink: PhotoStyle.secondary; enabled: false; opacity: 1 }
                        }
                        onClicked: folderPicker.open()
                    }
                    Repeater {
                        model: app.albums
                        delegate: AbstractButton {
                            id: albumRow
                            required property var modelData
                            width: navColumn.width; height: 32; hoverEnabled: true; activeFocusOnTab: true
                            Accessible.name: modelData.name
                            background: Rectangle { radius: 8; color: app.albumPath === albumRow.modelData.path ? PhotoStyle.selection : albumRow.hovered ? PhotoStyle.hover : "transparent"; border.width: albumRow.activeFocus ? 2 : 0; border.color: PhotoStyle.accent }
                            contentItem: Item {
                                PhotoButton { x:4; width:28; symbol:"photos/rectangle.stack"; ink:PhotoStyle.icon; enabled:false; opacity:1 }
                                Text { x:38; width:parent.width-44; anchors.verticalCenter:parent.verticalCenter; text:albumRow.modelData.name; elide:Text.ElideRight; textFormat:Text.PlainText; color:PhotoStyle.text; font.family:Theme.fontFamily; font.pixelSize:13 }
                            }
                            onClicked: app.chooseAlbum(modelData.path)
                        }
                    }
                }
                }
                Row {
                    x: 24; anchors.bottom: parent.bottom; anchors.bottomMargin: 42; spacing: 8
                    PhotoButton { symbol: "sun.max.fill"; text: "Light appearance"; selected: PhotoStyle.mode === "light"; onClicked: PhotoStyle.setMode("light") }
                    PhotoButton { symbol: "moon.fill"; text: "Dark appearance"; selected: PhotoStyle.mode === "dark"; onClicked: PhotoStyle.setMode("dark") }
                    PhotoButton { caption: "Auto"; text: "Follow IShell appearance"; selected: PhotoStyle.mode === "auto"; onClicked: PhotoStyle.setMode("auto") }
                }
                Text { x: 27; anchors.bottom: parent.bottom; anchors.bottomMargin: 22; width: 175; text: "Hidden folders are excluded"; wrapMode: Text.WordWrap; color: PhotoStyle.secondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
            }
            Item {
                id: content
                x: side.width; width: parent.width - x; height: parent.height
                Rectangle { anchors.fill: parent; color: app.fullscreen ? "#070708" : PhotoStyle.canvas }

                Rectangle {
                    visible: app.picking
                    z: 300; anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 58
                    color: PhotoStyle.canvas
                    Rectangle { width: parent.width; height: 1; color: "#33FFFFFF" }
                    Text { x: 16; anchors.verticalCenter: parent.verticalCenter; color: PhotoStyle.text; opacity: 0.6; font.pixelSize: 12
                        text: app.pickList.length ? app.pickList.length + (app.pickList.length === 1 ? " item selected" : " items selected") : "Click to select, double-click to choose" }
                    Row {
                        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter } spacing: 10
                        Rectangle { width: 82; height: 28; radius: 14; color: PhotoStyle.capsule
                            Text { anchors.centerIn: parent; text: "Cancel"; color: PhotoStyle.text; font.pixelSize: 13 }
                            MouseArea { anchors.fill: parent; onClicked: Qt.quit() } }
                        Rectangle { width: 92; height: 28; radius: 14; color: PhotoStyle.accent; opacity: app.pickList.length ? 1 : 0.4
                            Text { anchors.centerIn: parent; text: app.pickLabel; color: "white"; font.pixelSize: 13; font.weight: Font.DemiBold }
                            MouseArea { anchors.fill: parent; enabled: app.pickList.length > 0; onClicked: app.pickDone(app.pickList) } }
                    }
                }

                // Full-bleed library tiles. The toolbar floats over the photo grid, as in the approved Mac capture.
                GridView {
                    id: grid
                    anchors.fill: parent
                    visible: !app.viewing && app.section !== "Collections" && app.timeView === "All Photos" && !app.busy && app.shown.length > 0
                    clip: true
                    model: app.shown
                    cellWidth: width / Math.max(2, Math.round(width / app.tileSize))
                    cellHeight: cellWidth
                    topMargin: 0; bottomMargin: app.picking ? 94 : 36
                    currentIndex: app.selected
                    ScrollBar.vertical: ScrollBar {}
                    delegate: Item {
                        id: tile
                        required property var modelData
                        required property int index
                        width: grid.cellWidth; height: grid.cellHeight
                        Rectangle { anchors.fill: parent; anchors.margins: 1; color: PhotoStyle.skeleton }
                        Image {
                            anchors.fill: parent; anchors.margins: 1
                            source: tile.modelData.thumbnail || (tile.modelData.kind === "image" ? tile.modelData.url : "")
                            asynchronous: true; autoTransform: true
                            sourceSize: Qt.size(384, 384)
                            fillMode: Image.PreserveAspectCrop
                        }
                        Rectangle { anchors.fill: parent; anchors.margins: 2; color: "transparent"; border.width: app.selected === tile.index && grid.activeFocus ? 3 : 0; border.color: PhotoStyle.accent }
                        PhotoButton { anchors.left: parent.left; anchors.bottom: parent.bottom; symbol: "photos/heart.fill"; ink: "white"; visible: tile.modelData.favorite; enabled: false; opacity: 1 }
                        Rectangle { anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 7; width: 28; height: 22; radius: 6; color: "#80000000"; visible: tile.modelData.kind === "video"; PhotoButton { anchors.centerIn: parent; symbol: "play.fill"; ink: "white"; enabled: false; opacity: 1 } }
                        Rectangle { visible: app.picking && !!app.pickSet[tile.modelData.path]; anchors.fill: parent; anchors.margins: 1; color: "#4D0A84FF"; border.width: 3; border.color: PhotoStyle.accent
                            Rectangle { anchors { right: parent.right; top: parent.top; margins: 8 } width: 24; height: 24; radius: 12; color: PhotoStyle.accent; Text { anchors.centerIn: parent; text: "\u2713"; color: "white"; font.pixelSize: 15; font.bold: true } } }
                        MouseArea { anchors.fill: parent
                            onClicked: { app.selected = tile.index; grid.forceActiveFocus(); if (app.picking) app.pickToggle(tile.modelData.path); }
                            onDoubleClicked: { if (app.picking) app.pickDone([tile.modelData.path]); else { app.show(tile.index); scene.forceActiveFocus(); } } }
                        Accessible.role: Accessible.Button; Accessible.name: modelData.name
                        Accessible.onPressAction: app.show(index)
                    }
                }
                // Collection views group by a real date; selecting a group returns to its matching media.
                GridView {
                    id: collections
                    anchors.fill: parent; anchors.topMargin: 62; anchors.margins: 12
                    visible: !app.viewing && (app.section === "Collections" || app.timeView !== "All Photos") && !app.busy
                    clip: true
                    property var groups: {
                        const out = [], keys = {};
                        for (let i = 0; i < app.shown.length; ++i) {
                            const date = new Date(app.shown[i].mtime * 1000);
                            const key = Qt.formatDateTime(date, app.timeView === "Years" ? "yyyy" : "MMMM yyyy");
                            if (!keys[key]) { out.push({label:key, key:Qt.formatDateTime(date,"yyyy-MM"), image:app.shown[i].thumbnail, index:i}); keys[key] = true; }
                        }
                        return out;
                    }
                    model: groups
                    cellWidth: width / Math.max(2, Math.floor(width / 230)); cellHeight: cellWidth * 0.8
                    delegate: Item {
                        required property var modelData
                        width: collections.cellWidth; height: collections.cellHeight
                        Image { anchors.fill: parent; anchors.margins: 8; source: parent.modelData.image; fillMode: Image.PreserveAspectCrop; asynchronous: true }
                        Rectangle { anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom; anchors.margins: 8; height: 38; color: "#b0222224"; Text { anchors.centerIn: parent; text: modelData.label; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.DemiBold } }
                        MouseArea { anchors.fill: parent; onClicked: {
                            if (app.timeView === "Years") { app.yearFilter = modelData.label; app.timeView = "Months"; }
                            else { app.monthFilter = modelData.key; app.timeView = "All Photos"; app.section = "Library"; }
                        } }
                    }
                }
                Rectangle { anchors.fill: grid; color: PhotoStyle.canvas; visible: app.section === "Collections" && !app.viewing; z: -1 }

                Item {
                    id: viewer
                    anchors.fill: parent
                    anchors.topMargin: app.fullscreen ? 0 : 54
                    anchors.leftMargin: app.fullscreen ? 0 : 24
                    anchors.rightMargin: app.fullscreen ? 0 : 24
                    anchors.bottomMargin: app.controls && !app.fullscreen ? (app.current && app.current.kind === "video" ? 92 : 52) : 12
                    visible: opacity > 0
                    opacity: app.viewing ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: app.reducedMotion ? 0 : 180; easing.type: Easing.OutCubic } }
                    clip: true
                    Flickable {
                        id: pan
                        anchors.fill: parent
                        clip: true
                        contentWidth: Math.max(width, app.rotated ? picture.height : picture.width)
                        contentHeight: Math.max(height, app.rotated ? picture.width : picture.height)
                        boundsBehavior: Flickable.StopAtBounds
                        visible: app.current && app.current.kind === "image"
                        Image {
                            id: picture
                            x: (pan.contentWidth - width) / 2; y: (pan.contentHeight - height) / 2
                            width: (app.rotated ? viewer.height : viewer.width) * app.zoom; height: (app.rotated ? viewer.width : viewer.height) * app.zoom
                            source: app.current && app.current.kind === "image" ? app.current.url : ""
                            asynchronous: true; autoTransform: true
                            fillMode: Image.PreserveAspectFit
                            rotation: app.angle
                            onSourceChanged: { pan.contentX = 0; pan.contentY = 0; }
                            MouseArea {
                                anchors.fill: parent
                                onClicked: { if (app.fullscreen) app.controls = !app.controls; scene.forceActiveFocus(); }
                                onDoubleClicked: app.zoom = app.zoom > 1 ? 1 : 2
                                onWheel: wheel => {
                                    if (wheel.modifiers & Qt.ControlModifier) app.zoom = Math.max(1, Math.min(8, app.zoom + (wheel.angleDelta.y > 0 ? 0.25 : -0.25)));
                                    else if (app.zoom === 1) { if (wheel.angleDelta.y < 0) app.move(1); else app.move(-1); }
                                    else { wheel.accepted = false; return; }
                                    wheel.accepted = true;
                                }
                            }
                        }
                        PinchHandler { target: null; property real initial: 1; onActiveChanged: if (active) initial = app.zoom; onActiveScaleChanged: app.zoom = Math.max(1, Math.min(8, initial * activeScale)) }
                    }
                    VideoOutput { id: video; anchors.fill: parent; visible: app.current && app.current.kind === "video"; fillMode: VideoOutput.PreserveAspectFit }
                    MediaPlayer {
                        id: player
                        source: app.viewing && app.current && app.current.kind === "video" ? app.current.url : ""
                        videoOutput: video
                        audioOutput: AudioOutput { id: audio; volume: 0.8 }
                        onSourceChanged: stop()
                        onErrorOccurred: app.message("This video could not be played: " + errorString)
                    }
                    PhotoButton { anchors.centerIn: parent; width: 60; height: 60; symbol: "play.fill"; glass: true; visible: app.current && app.current.kind === "video" && player.playbackState !== MediaPlayer.PlayingState; text: "Play video"; onClicked: player.play() }
                    Rectangle { anchors.centerIn: parent; width: 220; height: 110; radius: 12; visible: picture.status === Image.Error && app.current && app.current.kind === "image"; color: PhotoStyle.skeleton; Text { anchors.fill: parent; anchors.margins: 16; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; wrapMode: Text.WordWrap; text: "This image format is not supported by the installed Qt image plugins."; color: PhotoStyle.secondary; font.pixelSize: 13 } }
                    Rectangle { anchors.fill: parent; visible: picture.status === Image.Loading && app.current && app.current.kind === "image"; color: PhotoStyle.skeleton; opacity: 0.6 }
                    HoverHandler { id: viewerHover }
                    PhotoButton { anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.left"; glass: true; text: "Previous"; visible: app.controls && viewerHover.hovered && app.selected > 0; onClicked: app.move(-1) }
                    PhotoButton { anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.right"; glass: true; text: "Next"; visible: app.controls && viewerHover.hovered && app.selected < app.shown.length - 1; onClicked: app.move(1) }
                }
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: film.top; anchors.bottomMargin: 2
                    visible: app.viewing && app.controls && app.current && app.current.kind === "video" && !app.fullscreen
                    height: 38; spacing: 8
                    PhotoButton { symbol: player.playbackState === MediaPlayer.PlayingState ? "pause.fill" : "play.fill"; text: "Play or pause"; onClicked: player.playbackState === MediaPlayer.PlayingState ? player.pause() : player.play() }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: app.timeText(player.position); font.pixelSize: 11; color: PhotoStyle.secondary }
                    PhotoSlider { width: Math.min(300, content.width - 260); value: player.duration ? player.position / player.duration : 0; onMoved: player.setPosition(value * player.duration); Accessible.name: "Video position" }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: app.timeText(player.duration); font.pixelSize: 11; color: PhotoStyle.secondary }
                    PhotoButton { symbol: audio.muted ? "speaker.slash.fill" : "speaker.wave.2.fill"; text: "Mute video"; onClicked: audio.muted = !audio.muted }
                }
                ListView {
                    id: film
                    anchors.left: parent.left; anchors.right: parent.right; anchors.bottom: parent.bottom
                    anchors.leftMargin: 20; anchors.rightMargin: 16; anchors.bottomMargin: 8
                    height: 36
                    visible: app.viewing && app.controls && !app.fullscreen
                    orientation: ListView.Horizontal
                    spacing: 3
                    clip: true
                    model: app.shown
                    currentIndex: app.selected
                    highlightRangeMode: ListView.ApplyRange
                    preferredHighlightBegin: width / 2 - 24; preferredHighlightEnd: width / 2 + 24
                    delegate: Rectangle {
                        required property var modelData
                        required property int index
                        width: index === app.selected ? 48 : 23; height: 36
                        radius: 3; color: PhotoStyle.line
                        clip: true
                        Image { anchors.fill: parent; source: modelData.thumbnail; asynchronous: true; fillMode: Image.PreserveAspectCrop }
                        Rectangle { anchors.fill: parent; color: "transparent"; border.color: PhotoStyle.accent; border.width: index === app.selected ? 2 : 0; radius: 3 }
                        MouseArea { anchors.fill: parent; onClicked: app.show(index) }
                    }
                }
                ShaderEffectSource { id: gridBackdrop; sourceItem: grid; hideSource: false; live: !app.viewing; visible: false }
                ShaderEffectSource { id: viewerBackdrop; sourceItem: viewer; hideSource: false; live: app.viewing && app.infoOpen; visible: false }
                // Native Photos toolbar proportions: back/zoom at left, filename centered, action capsule at right.
                Rectangle {
                    id: toolbar
                    width: parent.width; height: 54; z: 10
                    visible: !app.fullscreen || app.controls
                    color: app.viewing ? PhotoStyle.toolbar : "transparent"
                    PhotoGlass { sourceTexture: app.viewing ? null : gridBackdrop; sourceSurface: grid; x: app.viewing ? 52 : Math.max(170, content.width * 0.24) - 4; y: 10; width: app.viewing ? 124 : 76; height: 34; radius: 17; tint: app.viewing ? PhotoStyle.capsule : "#70505050"; visible: content.width > 640 }
                    Row {
                        x: app.viewing ? 8 : Math.max(170, content.width * 0.24); anchors.verticalCenter: parent.verticalCenter; spacing: 4
                        PhotoButton { visible: app.viewing || !app.sidebar; symbol: app.viewing ? "chevron.left" : "photos/sidebar.left"; text: app.viewing ? "Back to Library" : "Show or hide sidebar"; glass: true; onClicked: app.viewing ? app.back() : app.sidebar = !app.sidebar }
                        Row {
                            visible: content.width > 640
                            spacing: 0
                            PhotoButton { width: app.viewing ? 22 : 34; caption: "−"; text: "Zoom out"; onClicked: app.viewing ? app.zoom = Math.max(1, app.zoom - 0.25) : app.tileSize = Math.max(80, app.tileSize - 25) }
                            PhotoSlider { visible: app.viewing; width: 80; from: app.viewing ? 1 : 80; to: app.viewing ? 8 : 320; value: app.viewing ? app.zoom : app.tileSize; onMoved: app.viewing ? app.zoom = value : app.tileSize = value; Accessible.name: "Zoom" }
                            PhotoButton { width: app.viewing ? 22 : 34; caption: "+"; text: "Zoom in"; onClicked: app.viewing ? app.zoom = Math.min(8, app.zoom + 0.25) : app.tileSize = Math.min(320, app.tileSize + 25) }
                        }
                    }
                    PhotoButton {
                        x: content.width * 0.49; y: 10; visible: !app.viewing && content.width > 620 && content.width <= 1000
                        caption: app.section === "Library" ? "All Photos ⌃" : app.section + " ⌃"
                        text: "Filter photos and videos"; glass: true
                        onClicked: filterMenu.popup()
                    }
                    PhotoGlass {
                        sourceTexture: gridBackdrop; sourceSurface: grid
                        visible: !app.viewing && content.width > 1000
                        x: content.width * 0.40; y: 10; width: 270; height: 34; radius: 17
                        tint: "#70505050"
                        Row {
                            anchors.fill: parent; anchors.margins: 3
                            Repeater {
                                model: ["Years", "Months", "All Photos"]
                                delegate: AbstractButton {
                                    required property string modelData
                                    width: 88; height: 28; hoverEnabled: true; activeFocusOnTab: true
                                    Accessible.name: modelData
                                    background: Rectangle { radius: 14; color: app.timeView === parent.modelData ? "#70ffffff" : parent.hovered ? "#30ffffff" : "transparent"; border.width: parent.activeFocus ? 2 : 0; border.color: PhotoStyle.accent }
                                    contentItem: Text { text: parent.modelData; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                    onClicked: app.setTimeView(modelData)
                                }
                            }
                        }
                    }
                    Column {
                        x: app.viewing ? (content.width > 800 ? 200 : 48) : 12
                        y: 9
                        width: app.viewing ? Math.max(80, content.width - x - 260) : 140
                        Text { width: parent.width; horizontalAlignment: app.viewing ? Text.AlignHCenter : Text.AlignLeft; textFormat: Text.PlainText; text: app.viewing && app.current ? app.current.name : app.albumPath ? app.albumPath.split("/").pop() : app.section; elide: Text.ElideMiddle; color: app.viewing ? PhotoStyle.text : "white"; font.family: Theme.fontFamily; font.pixelSize: 13; font.weight: Font.DemiBold }
                        Text { width: parent.width; horizontalAlignment: app.viewing ? Text.AlignHCenter : Text.AlignLeft; text: app.viewing ? app.dateText(app.current) + "   ·   " + (app.selected + 1) + " of " + app.shown.length : (app.shown.length ? Qt.formatDateTime(new Date(app.shown[0].mtime * 1000), "MMM d, yyyy") : "") + "   ·   " + app.shown.length + " items"; elide: Text.ElideRight; color: app.viewing ? PhotoStyle.secondary : "#eeeeee"; font.family: Theme.fontFamily; font.pixelSize: 11 }
                    }
                    PhotoGlass { sourceTexture: app.viewing ? null : gridBackdrop; sourceSurface: grid; x: rightActions.x - 4; y: 10; width: rightActions.width + 8; height: 34; radius: 17; tint: app.viewing ? PhotoStyle.capsule : "#70505050" }
                    Row {
                        id: rightActions
                        anchors.right: parent.right; anchors.rightMargin: 9; anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        PhotoButton { symbol: "info.circle"; text: "Photo information"; enabled: !!app.current; selected: app.infoOpen; onClicked: { app.infoOpen = !app.infoOpen; if (app.infoOpen) app.readInfo(); } }
                        PhotoButton { symbol: "square.and.arrow.up"; text: "Share"; enabled: !!app.current; onClicked: shareMenu.popup() }
                        PhotoButton { symbol: app.current && app.current.favorite ? "photos/heart.fill" : "photos/heart"; text: "Favorite"; enabled: !!app.current && !mutation.running; ink: app.current && app.current.favorite ? "#f04457" : PhotoStyle.icon; onClicked: app.favorite() }
                        PhotoButton { symbol: "slider.horizontal.3"; text: "Edit"; enabled: !!app.current; visible: app.viewing; onClicked: { player.pause(); app.editing = true; } }
                        PhotoButton { symbol: "photos/rotate.left"; text: "Rotate view left"; enabled: app.viewing && app.current && app.current.kind === "image"; visible: app.viewing; onClicked: app.angle -= 90 }
                        PhotoButton { symbol: "magnifyingglass"; text: "Search"; visible: !app.viewing; onClicked: { search.visible = !search.visible; if (search.visible) search.forceActiveFocus(); else app.query = ""; } }
                        PhotoButton { symbol: "plus"; text: "Open folder or file"; visible: !app.viewing; onClicked: openMenu.popup() }
                        PhotoButton { symbol: "photos/arrow.up.left.and.arrow.down.right"; text: "Full screen"; visible: app.viewing; onClicked: app.fullscreen = !app.fullscreen }
                    }
                }
                TextField {
                    id: search
                    visible: false; z: 20
                    y: 10; height: 34; anchors.right: parent.right; anchors.rightMargin: 14
                    width: Math.min(260, content.width - 54)
                    leftPadding: 34; rightPadding: 32
                    background: Rectangle { radius: 17; color: PhotoStyle.capsule; border.width: search.activeFocus ? 2 : 1; border.color: search.activeFocus ? PhotoStyle.accent : PhotoStyle.line }
                    PhotoButton { x: 2; height: parent.height; symbol: "magnifyingglass"; enabled: false; opacity: 1 }
                    PhotoButton { anchors.right: parent.right; height: parent.height; symbol: "photos/xmark"; text: "Close search"; onClicked: { search.visible = false; app.query = ""; scene.forceActiveFocus(); } }
                    placeholderText: "Search filenames"
                    text: app.query
                    onTextEdited: { app.query = text; app.selected = 0; }
                    Keys.onEscapePressed: { visible = false; app.query = ""; scene.forceActiveFocus(); }
                }
                Menu {
                    id: filterMenu
                    background: Rectangle { radius: 10; color: PhotoStyle.panel; border.color: PhotoStyle.line }
                    MenuItem { text: "Years"; onTriggered: app.setTimeView("Years") }
                    MenuItem { text: "Months"; onTriggered: app.setTimeView("Months") }
                    MenuSeparator {}
                    MenuItem { text: "All Photos"; onTriggered: app.choose("Library") }
                    MenuItem { text: "Favorites"; onTriggered: app.choose("Favorites") }
                    MenuItem { text: "Photos"; onTriggered: app.choose("Photos") }
                    MenuItem { text: "Videos"; onTriggered: app.choose("Videos") }
                    MenuItem { text: "Screenshots"; onTriggered: app.choose("Screenshots") }
                }
                Menu {
                    id: shareMenu
                    background: Rectangle { radius: 10; color: PhotoStyle.panel; border.color: PhotoStyle.line }
                    MenuItem {
                        text: "Copy File"; enabled: !!app.current && !clipboard.running
                        onTriggered: { clipboard.command = ["wl-copy", "--type", "text/uri-list", app.current.url + "\r\n"]; clipboard.running = true; }
                    }
                    MenuSeparator {}
                    MenuItem { text: "Show in Finder"; enabled: !!app.current; onTriggered: app.reveal() }
                }
                Menu {
                    id: openMenu
                    background: Rectangle { radius: 10; color: PhotoStyle.panel; border.color: PhotoStyle.line }
                    MenuItem { text: "Choose Folder…"; onTriggered: folderPicker.open() }
                    MenuItem { text: "Open Photo or Video…"; onTriggered: filePicker.open() }
                    MenuSeparator {}
                    MenuItem { text: "Light Appearance"; onTriggered: PhotoStyle.setMode("light") }
                    MenuItem { text: "Dark Appearance"; onTriggered: PhotoStyle.setMode("dark") }
                    MenuItem { text: "Follow IShell"; onTriggered: PhotoStyle.setMode("auto") }
                    MenuSeparator {}
                    MenuItem { text: "Refresh"; onTriggered: app.load(app.folder) }
                }
                PhotoGlass {
                    id: infoPanel
                    sourceTexture: viewerBackdrop; sourceSurface: viewer
                    tint: PhotoStyle.dark ? "#d0252525" : "#e8fbfbfd"
                    z: 22
                    visible: app.infoOpen && !!app.current
                    width: Math.min(300, content.width - 36)
                    height: infoColumn.implicitHeight + 36
                    anchors.right: parent.right; anchors.rightMargin: 18; y: 64
                    radius: 16; border.color: PhotoStyle.line
                    Column {
                        id: infoColumn
                        x: 18; y: 18; width: parent.width - 36; spacing: 10
                        Row { width: parent.width; Text { width: infoColumn.width - 34; text: "Info"; font.family: Theme.fontFamily; font.pixelSize: 16; font.weight: Font.DemiBold; color: PhotoStyle.text } PhotoButton { symbol: "photos/xmark"; text: "Close information"; height: 24; onClicked: app.infoOpen = false } }
                        Text { width: parent.width; textFormat: Text.PlainText; text: app.current ? app.current.name : ""; wrapMode: Text.Wrap; color: PhotoStyle.text; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold }
                        Text { width: parent.width; text: app.dateText(app.current); wrapMode: Text.Wrap; color: PhotoStyle.secondary; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        Rectangle { width: parent.width; height: 1; color: PhotoStyle.line }
                        Text { width: parent.width; text: metadata.running ? "Reading information…" : app.details.error || ((app.details.format || "") + "   " + app.sizeText(app.current ? app.current.size : 0) + "\n" + (app.details.width || "–") + " × " + (app.details.height || "–") + (app.details.camera ? "\n" + app.details.camera : "") + (app.details.taken ? "\n" + app.details.taken : "") + (app.details.iso ? "\nISO " + app.details.iso : "") + (app.details.focal ? "   " + app.details.focal + " mm" : "") + (app.details.aperture ? "   ƒ/" + app.details.aperture : "") + (app.details.exposure ? "   " + (app.details.exposure < 1 ? "1/" + Math.round(1 / app.details.exposure) : app.details.exposure) + " s" : "")); wrapMode: Text.Wrap; color: PhotoStyle.secondary; lineHeight: 1.4; font.family: Theme.fontFamily; font.pixelSize: 12 }
                        Text { width: parent.width; text: app.current ? app.current.path : ""; wrapMode: Text.WrapAnywhere; color: PhotoStyle.secondary; font.family: Theme.fontFamily; font.pixelSize: 11 }
                        Button { text: "Move to Trash…"; flat: true; onClicked: trashConfirm.open() }
                    }
                }
                Dialog {
                    id: trashConfirm
                    anchors.centerIn: parent
                    title: "Move this item to Trash?"
                    modal: true
                    standardButtons: Dialog.Cancel
                    Column { spacing: 16; Text { text: "You can restore it using your file manager."; color: PhotoStyle.secondary } Button { text: "Move to Trash"; onClicked: { app.action("trash"); trashConfirm.close(); } } }
                }
                Column {
                    anchors.centerIn: parent; width: Math.min(380, parent.width - 48); spacing: 14
                    visible: !app.busy && !app.shown.length
                    Text { width: parent.width; text: app.error ? "Unable to open library" : app.query ? "No Results" : "No Photos"; horizontalAlignment: Text.AlignHCenter; font.family: Theme.fontFamily; font.pixelSize: 24; font.weight: Font.DemiBold; color: PhotoStyle.text }
                    Text { width: parent.width; text: app.error || (app.query ? "Try another filename." : "Choose a folder containing photos and videos. Hidden folders are excluded."); wrapMode: Text.WordWrap; horizontalAlignment: Text.AlignHCenter; font.family: Theme.fontFamily; font.pixelSize: 13; color: PhotoStyle.secondary }
                    Button { anchors.horizontalCenter: parent.horizontalCenter; text: "Choose Folder…"; onClicked: folderPicker.open() }
                    TextField { id: folderInput; width: parent.width; placeholderText: "Or enter a folder path and press Enter"; onAccepted: { app.load(text); scene.forceActiveFocus(); } }
                }
                Grid {
                    anchors.fill: parent; anchors.topMargin: 60; anchors.margins: 4
                    columns: 4; spacing: 4
                    visible: app.busy
                    Repeater { model: 16; Rectangle { width: (content.width - 24) / 4; height: width; color: index % 3 === 0 ? PhotoStyle.skeleton : PhotoStyle.inset } }
                }
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; anchors.bottom: parent.bottom; anchors.bottomMargin: 64; z: 30; visible: app.feedback !== ""; width: Math.min(parent.width - 48, toast.implicitWidth + 36); height: toast.implicitHeight + 24; radius: 14; color: "#ed323235"; Text { id: toast; anchors.centerIn: parent; width: Math.min(implicitWidth, content.width - 84); text: app.feedback; wrapMode: Text.WordWrap; color: "white"; font.family: Theme.fontFamily; font.pixelSize: 13 } }
            }
        }
                Loader {   // the iPhone-style editor covers the whole window
                    anchors.fill: parent; z: 100; active: app.editing && !!app.current
                    sourceComponent: PhotoEditor {
                        path: app.current ? app.current.path : ""; isVideo: !!app.current && app.current.kind === "video"
                        onClosed: app.editing = false
                        onSaved: p => { app.editing = false; app.load(p); }
                    }
                }
        // Applies to this app window only; no compositor rules or shell reloads.
        onVisibleChanged: if (visible) scene.forceActiveFocus()
    }
    onFullscreenChanged: controls = !fullscreen

}
