pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// User settings, read from ~/.config/ishell/settings.json and re-read live when the file changes.
// The settings app writes it with set(); every process sees the change.
//
//   { "menuBar": { "style": "glass" },     style: "opaque" | "transparent" | "glass"
//     "appearance": "light",               "light" | "dark" | "auto"
//     "language": "en",                    "en" | "es"
//     "accent": "blue",                    blue purple pink red orange yellow green graphite
//     "wallpaper": { "source": "", "folder": "", "fit": "fill" } }   fit: fill | fit | center
Singleton {
    id: root

    property var data: ({})

    readonly property string menuBarStyle: {
        const s = data.menuBar ? data.menuBar.style : undefined;
        return ["opaque", "transparent", "glass"].indexOf(s) >= 0 ? s : "glass";
    }

    readonly property string appearance: ["light", "dark", "auto"].indexOf(data.appearance) >= 0 ? data.appearance : "light"
    readonly property string accent: typeof data.accent === "string" ? data.accent : "blue"
    // mouse pointer: "apple" (macOS original, default) | "astrax" (Bibata-ArrowBare); applied by scripts/cursor-apply.sh
    // Apple cursor, advanced: which pointer groups keep their own image (arrow, hand, text, other). A hidden group shows the first enabled one. At least one stays on.
    readonly property var cursorShapes: data.cursor && data.cursor.shapes && typeof data.cursor.shapes === "object" ? data.cursor.shapes : ({})
    function cursorShapeOn(id) { return cursorShapes[id] !== false; }
    readonly property string cursorTheme: "astrax"

    readonly property string language: data.language === "es" ? "es" : "en"

    // wallpaper: "" = iShell draws none; "builtin:<id>" = a built-in art; otherwise an image path
    readonly property string wallpaperSource: data.wallpaper && typeof data.wallpaper.source === "string" ? data.wallpaper.source : ""
    readonly property string wallpaperFolder: data.wallpaper && typeof data.wallpaper.folder === "string" && data.wallpaper.folder !== ""
        ? data.wallpaper.folder : Quickshell.env("HOME") + "/Pictures/Wallpapers"
    // video wallpapers (mp4, mkv, mov, webm): sound off by default; pause while windows cover the desktop
    readonly property bool wallpaperVideoAudio: !!(data.wallpaper && data.wallpaper.videoAudio === true)
    // Liquid Glass (the shayann07/liquidglass material, components/liquidglass) for the menus and popups; off = the old frost (blur + tint + outline)
    // Bluetooth devices (addresses) with Auto-connect on: iShell keeps trying to connect them while they are off (modules/BtAutoConnect.qml)
    readonly property var btAutoConnect: data.bluetooth && Array.isArray(data.bluetooth.autoconnect) ? data.bluetooth.autoconnect : []
    readonly property var btPaused: data.bluetooth && data.bluetooth.paused && typeof data.bluetooth.paused === "object" ? data.bluetooth.paused : ({})
    function btAutoConnectOn(addr) { return btAutoConnect.indexOf(addr) >= 0; }
    function btSetAutoConnect(addr, on) {
        const l = btAutoConnect.filter(a => a !== addr);
        if (on) l.push(addr);
        set("bluetooth.autoconnect", l);
    }
    // iShell's own Dock (modules/Dock.qml), off by default: "dock": { enabled, position: bottom|left|right, size, magnification, zoom, allScreens, apps: [desktop ids] }
    readonly property var dockData: data.dock && typeof data.dock === "object" ? data.dock : ({})
    readonly property bool dockEnabled: false  // the Astrax Dock is the only Dock
    readonly property string dockPosition: ["left", "right"].indexOf(dockData.position) >= 0 ? dockData.position : "bottom"
    readonly property real dockSize: typeof dockData.size === "number" ? Math.max(32, Math.min(96, dockData.size)) : 52
    readonly property bool dockMagnification: dockData.magnification !== false
    readonly property real dockZoom: typeof dockData.zoom === "number" ? Math.max(100, Math.min(220, dockData.zoom)) : 160
    readonly property bool dockAllScreens: dockData.allScreens === true
    readonly property var dockApps: Array.isArray(dockData.apps) ? dockData.apps : ["org.kde.dolphin", "brave-browser", "kitty", "code"]
    // Control Center layout: "mac" (default) or "iphone"
    readonly property string controlLayout: data.control && data.control.layout === "iphone" ? "iphone" : "mac"
    // Liquid Glass Tint Amount, 0 (Clear) to 100 (Tinted); 50 is Apple's default. Read by every Liquid Glass surface (menus, and the Dock through glass.tint)
    // Apple Account row at the top of System Settings (cosmetic): data.account = { name, email, photo } in ~/.config/ishell/settings.json
    readonly property string accountName: data.account && typeof data.account.name === "string" ? data.account.name : ""
    readonly property string accountEmail: data.account && typeof data.account.email === "string" ? data.account.email : ""
    readonly property string accountPhoto: data.account && typeof data.account.photo === "string" ? data.account.photo : ""
    // Desktop widgets (modules/DeskWidgets.qml, widgets/): [{ id, type, x, y, look: dark|light|vibrant, cfg: {} }]
    readonly property var deskWidgets: Array.isArray(data.deskWidgets) ? data.deskWidgets : []
    readonly property string accountPhone: data.account && typeof data.account.phone === "string" ? data.account.phone : ""
    readonly property string accountIcloud: data.account && typeof data.account.icloud === "string" ? data.account.icloud : ""
    readonly property var accountFamily: data.account && Array.isArray(data.account.family) ? data.account.family : []
    readonly property var accountDevices: data.account && Array.isArray(data.account.devices) ? data.account.devices : []
    // names given to the Finder tag colours ("Green" -> "Colegio"); the files keep the colour id, only what is shown changes
    readonly property var tagNames: data.tags && data.tags.names && typeof data.tags.names === "object" ? data.tags.names : ({})
    readonly property real liquidGlassTint: data.liquidGlass && typeof data.liquidGlass.tint === "number" ? Math.max(0, Math.min(100, data.liquidGlass.tint)) : 50
    readonly property bool liquidGlassMenus: !(data.liquidGlass && data.liquidGlass.menus === false)
    // menu glass material: MacShell's (components/macglass, MIT) by default; off = shayann07/liquidglass (components/liquidglass)
    readonly property bool macGlassMenus: !(data.liquidGlass && data.liquidGlass.macMenus === false)
    // windows (Settings > Appearance > Windows): opacity of iShell's own apps, 0-100; defaults = the compositor's 0.95 / 0.85
    readonly property real windowsActive: data.windows && typeof data.windows.active === "number" ? Math.max(30, Math.min(100, data.windows.active)) : 95
    readonly property real windowsInactive: data.windows && typeof data.windows.inactive === "number" ? Math.max(30, Math.min(100, data.windows.inactive)) : 85
    readonly property bool wallpaperPauseCovered: !(data.wallpaper && data.wallpaper.pauseCovered === false)
    readonly property string wallpaperVideoFolder: data.wallpaper && typeof data.wallpaper.videoFolder === "string" ? data.wallpaper.videoFolder : ""
    readonly property string wallpaperFit: data.wallpaper && ["fill", "fit", "center"].indexOf(data.wallpaper.fit) >= 0 ? data.wallpaper.fit : "fill"

    // notifications: { "dnd": false, "style": "corner" | "island", "seconds": 5, "sound": true, "previews": true }
    readonly property var notifications: data.notifications && typeof data.notifications === "object" ? data.notifications : ({})
    readonly property bool notifDnd: notifications.dnd === true
    // The Island switches are the single source of truth for banner placement.
    property var islandNotifications: null
    readonly property string notifStyle: islandNotifications !== null
        && islandNotifications.enabled !== false
        && islandNotifications.replacePopups !== false
        && islandNotifications.showNotifications !== false ? "island" : "corner"
    FileView {
        path: Quickshell.env("HOME") + "/.config/ishell/desktop.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { const value = JSON.parse(text()); root.islandNotifications = value.island || {}; }
            catch (e) { root.islandNotifications = null; }
        }
        onLoadFailed: root.islandNotifications = null
    }
    readonly property int notifSeconds: typeof notifications.seconds === "number" ? Math.max(2, Math.min(30, notifications.seconds)) : 5
    readonly property bool notifSound: notifications.sound !== false
    readonly property bool notifPreviews: notifications.previews !== false

    // title bar buttons: { "redQuits": true, "yellowToTray": true } (read by ~/scripts/genie-close.py and the tray menu)
    readonly property var windows: data.windows && typeof data.windows === "object" ? data.windows : ({})
    readonly property bool redQuits: windows.redQuits !== false
    readonly property bool yellowToTray: windows.yellowToTray !== false

    // boot splash options (see apps/settings/StartupPane.qml, scripts/startup-theme.py)
    readonly property var startup: data.startup && typeof data.startup === "object" ? data.startup : ({})

    // screenshot toolbar: { "mode": "screen|window|area|recscreen|recarea", "dest": "desktop|documents|screenshots|clipboard",
    //   "timer": 0|5|10, "thumbnail": true, "remember": true, "pointer": false }
    readonly property var screenshot: data.screenshot && typeof data.screenshot === "object" ? data.screenshot : ({})

    // plugins: { "<id>": { "enabled": true, "<option>": value } }. Everything is off until the user turns it on.
    readonly property var plugins: data.plugins && typeof data.plugins === "object" ? data.plugins : ({})
    function plugin(id, key, def) {
        const p = plugins[id];
        return p && typeof p === "object" && p[key] !== undefined ? p[key] : def;
    }

    readonly property bool siriQuiet: !!(data.assistant && data.assistant.quiet === true)
    readonly property string siriActivation: data.assistant && data.assistant.activation === "wake" ? "wake" : "button"

    // Assistant mascot. Existing installations default to a purple sphere.
    readonly property var mascot: data.assistant && data.assistant.mascot && typeof data.assistant.mascot === "object" ? data.assistant.mascot : ({})
    readonly property bool mascotEnabled: mascot.enabled !== false
    readonly property string mascotVisibility: mascot.visibility === "active" ? "active" : "always"
    readonly property string mascotShape: ["circle", "triangle", "square", "cloud", "teardrop", "puff"].indexOf(mascot.shape) >= 0 ? mascot.shape : "circle"
    readonly property color mascotColor: typeof mascot.color === "string" && /^#[0-9a-fA-F]{6}$/.test(mascot.color) ? mascot.color : "#8a5cf6"
    readonly property bool mascotReducedMotion: mascot.reducedMotion === true

    // set("menuBar.style", "glass"): update one value, keep the rest, write the file
    function set(path, value) {
        const next = JSON.parse(JSON.stringify(data));
        const parts = path.split(".");
        let o = next;
        for (let i = 0; i < parts.length - 1; i++) {
            if (typeof o[parts[i]] !== "object" || o[parts[i]] === null) o[parts[i]] = {};
            o = o[parts[i]];
        }
        o[parts[parts.length - 1]] = value;
        root.data = next;
        file.setText(JSON.stringify(next, null, 2) + "\n");
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/ishell/settings.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.data = JSON.parse(text()); } catch (e) { root.data = ({}); } }
    }
}
