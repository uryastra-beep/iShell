import QtQuick
import Quickshell
import "../"
import "../components"

// The macOS desktop context menu (right click on the desktop), English like the system's. The glass refracts the
// wallpaper itself, so it needs no screen capture. Rows with nothing to act on yet (stacks, view options...) are dimmed.
Item {
    id: dm
    property var backdrop: null           // ShaderEffectSource of the wallpaper
    property bool open: false
    property real px: 0
    property real py: 0
    property bool importOpen: false
    property var icons: null              // DesktopIcons (Clean Up)
    property bool itemMode: false         // true: menu of selected icons
    property var itemPaths: []

    function openAt(x, y) { itemMode = false; importOpen = false; px = x; py = y; open = true; }
    function openItem(x, y, paths) { itemMode = true; itemPaths = paths; importOpen = false; px = x; py = y; open = true; }
    function q(p) { return "'" + p.replace(/'/g, "'\\''") + "'"; }
    readonly property string qs_: itemPaths.map(q).join(" ")
    readonly property int n: itemPaths.length
    readonly property bool oneImage: n === 1 && /\.(png|jpe?g|webp|bmp|gif)$/i.test(itemPaths[0] || "")
    function openAll() {
        const cmds = itemPaths.map(p => /\.desktop$/.test(p) ? "gio launch " + q(p) : "xdg-open " + q(p));
        run(cmds.join("; "));
    }
    function close() { open = false; importOpen = false; }
    function run(cmd) { Quickshell.execDetached(["sh", "-c", cmd]); close(); }

    readonly property real menuW: 216
    readonly property real menuH: 22 + 24 * 9 + 9 * 3 + 6   // rows + separators + padding (measured below by the panel)
    readonly property real mx: Math.max(6, Math.min(width - menuW - 6, px))
    readonly property real my: Math.max(6, Math.min(height - (itemMode ? 520 : 300), py))

    Loader {
        active: dm.open && !dm.itemMode
        x: dm.mx
        y: dm.my
        sourceComponent: GlassPanel {
            id: panel
            width: dm.menuW
            pad: 5
            backdrop: dm.backdrop; forceFrost: true; refraction: 0.2
            origin: Qt.vector2d(dm.mx, dm.my)
            screenSize: Qt.vector2d(dm.width, dm.height)
            Column {
                width: parent.width
                DesktopRow { text: "New Folder"; svg: "folder.badge.plus"
                    onTriggered: dm.run("d=\"$(xdg-user-dir DESKTOP)\"; mkdir -p \"$d\"; n=\"untitled folder\"; i=2; while [ -e \"$d/$n\" ]; do n=\"untitled folder $i\"; i=$((i+1)); done; mkdir \"$d/$n\"") }
                DesktopRow { separator: true }
                DesktopRow { text: "Get Info"; svg: "info.circle"
                    onTriggered: dm.run("xdg-open \"$(xdg-user-dir DESKTOP)\"") }
                DesktopRow { text: "Change Wallpaper…"; onTriggered: { Sys.openSettings("wallpaper"); dm.close(); } }
                DesktopRow { text: "Edit Widgets…"; onTriggered: { Sys.widgetsEditing = true; dm.close(); } }
                DesktopRow { separator: true }
                DesktopRow { text: "Use Stacks"; svg: "square.grid.3x3.fill"; enabled: false }
                DesktopRow { text: "Sort By"; svg: "arrow.up.arrow.down"; submenu: true; enabled: false }
                DesktopRow { text: "Clean Up"; svg: "square.grid.3x3"; onTriggered: { if (dm.icons) dm.icons.cleanUp(); dm.close(); } }
                DesktopRow { text: "Clean Up By"; submenu: true; enabled: false }
                DesktopRow { text: "Show View Options"; svg: "slider.horizontal.3"; enabled: false }
                DesktopRow { separator: true }
                DesktopRow {
                    text: "Import from iPhone"; svg: "iphone"; submenu: true; active: dm.importOpen
                    onTriggered: dm.importOpen = !dm.importOpen
                    onHovered: dm.importOpen = true
                }
            }
        }
    }
    // right click on an icon: the macOS item menu. Rows that need Finder features IShell does not have are dimmed.
    Loader {
        active: dm.open && dm.itemMode
        x: dm.mx
        y: dm.my
        sourceComponent: GlassPanel {
            width: dm.menuW + 10
            pad: 5
            backdrop: dm.backdrop; forceFrost: true; refraction: 0.2
            origin: Qt.vector2d(dm.mx, dm.my)
            screenSize: Qt.vector2d(dm.width, dm.height)
            Column {
                width: parent.width
                DesktopRow { text: "New Folder with Selection (" + dm.n + (dm.n === 1 ? " Item)" : " Items)"); svg: "folder.badge.plus"
                    onTriggered: dm.run("d=\"$(dirname " + dm.q(dm.itemPaths[0]) + ")\"; mkdir -p \"$d/New Folder With Items\" && mv " + dm.qs_ + " \"$d/New Folder With Items/\"") }
                DesktopRow { text: "Open"; svg: "arrow.up.forward.app"; onTriggered: dm.openAll() }
                DesktopRow { text: "Open With"; submenu: true; enabled: false }
                DesktopRow { separator: true }
                DesktopRow { text: "Move to Trash"; svg: "trash"; onTriggered: dm.run("gio trash " + dm.qs_) }
                DesktopRow { separator: true }
                DesktopRow { text: "Get Info"; svg: "info.circle"; onTriggered: dm.run("xdg-open \"$(dirname " + dm.q(dm.itemPaths[0]) + ")\"") }
                DesktopRow { text: "Rename…"; svg: "pencil"; enabled: false }
                DesktopRow { text: "Compress"; svg: "folder"
                    onTriggered: dm.run("cd \"$(dirname " + dm.q(dm.itemPaths[0]) + ")\"; n=" + (dm.n === 1 ? "\"$(basename " + dm.q(dm.itemPaths[0]) + ")\"" : "Archive") + "; set -- " + dm.itemPaths.map(p => dm.q(p.substring(p.lastIndexOf('/') + 1))).join(" ") + "; if command -v zip >/dev/null; then zip -rq \"$n.zip\" \"$@\"; else tar czf \"$n.tar.gz\" \"$@\"; fi") }
                DesktopRow { text: "Duplicate"; svg: "plus.square.on.square"
                    onTriggered: dm.run("for f in " + dm.qs_ + "; do cp -rn \"$f\" \"$f copy\"; done") }
                DesktopRow { text: "Make Alias"; svg: "arrowshape.turn.up.right.fill"
                    onTriggered: dm.run("for f in " + dm.qs_ + "; do ln -sn \"$f\" \"$f alias\"; done") }
                DesktopRow { text: "Quick Look"; svg: "eye"; enabled: false }
                DesktopRow { separator: true }
                DesktopRow { text: "Copy"
                    onTriggered: dm.run("for f in " + dm.qs_ + "; do printf 'file://%s\\n' \"$f\"; done | wl-copy -t text/uri-list") }
                DesktopRow { text: "Share…"; svg: "square.and.arrow.up"; enabled: false }
                DesktopRow { separator: true }
                Item {
                    width: parent.width; height: 26
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        x: 10; spacing: 6
                        Repeater {
                            model: ["#ff5f57", "#ff9f0a", "#ffd60a", "#30d158", "#0a84ff", "#bf5af2", "#98989d"]
                            Rectangle { required property string modelData; width: 12; height: 12; radius: 6; color: modelData }
                        }
                    }
                }
                DesktopRow { text: "Tags…"; svg: "tag"; enabled: false }
                DesktopRow { separator: true }
                DesktopRow { text: "Quick Actions"; submenu: true; enabled: false }
                DesktopRow { separator: true }
                DesktopRow { text: "Set Desktop Picture"; svg: "photo.on.rectangle"; enabled: dm.oneImage
                    onTriggered: { Settings.set("wallpaper.source", dm.itemPaths[0]); dm.close(); } }
            }
        }
    }
    Loader {
        active: dm.open && dm.importOpen
        x: dm.mx + dm.menuW + 2
        y: dm.my + 22 + 24 * 8 + 9 * 4 - 6
        sourceComponent: GlassPanel {
            width: 190
            pad: 5
            backdrop: dm.backdrop; forceFrost: true; refraction: 0.2
            origin: Qt.vector2d(dm.mx + dm.menuW + 2, dm.my)
            screenSize: Qt.vector2d(dm.width, dm.height)
            Column {
                width: parent.width
            }
        }
    }
}
