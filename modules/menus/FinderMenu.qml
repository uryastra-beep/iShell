import QtQuick
import Quickshell
import Quickshell.Io
import "../../"
import "../../components"

// The Finder's menu bar menus (File, Edit, View, Go, Window, Help), always on the bar.
// macOS 27 draws these menus with no item icons (only checkmarks for the view modes), so there are none here.
// Actions go to the Finder app over IPC (finder.qml, target "finder"); its state (view, hidden files...) comes from a file.
GlassPanel {
    id: m
    width: 260
    property string which: "file"
    signal done()

    property var st: ({ view: "icons", showHidden: false, showPathBar: true })
    FileView {
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/ishell-finder-state.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { m.st = JSON.parse(text()); } catch (e) {} }
    }

    function ipc(fn, args) {
        // if the Finder is not running, start it first and then send the action
        Sys.run(["sh", "-c", "F=\"$1\"; shift; qs -p \"$F\" ipc call finder \"$@\" 2>/dev/null || { setsid -f qs -p \"$F\" --no-duplicate >/dev/null 2>&1; sleep 2; qs -p \"$F\" ipc call finder \"$@\"; }",
                 "sh", Quickshell.shellPath("finder.qml"), fn].concat(args || []));
        m.done();
    }
    function row(t, fn, args, extra) { return Object.assign({ t: t, fn: fn || "", args: args || [] }, extra || {}); }
    readonly property var sep: ({ sep: true })

    readonly property var menus: ({
        file: [
            { t: "New Finder Window", open: true },
            row("New Folder", "newFolder"), row("New Folder with Selection"),
            sep,
            row("Open", "openSelection"),
            sep,
            row("Move to Trash", "trash", [], { hint: "Delete" }), row("Delete Immediately…", "deleteNow", [], { hint: "Shift+Delete" }), row("Empty Trash…", "emptyTrash"), row("Put Back", "putBack"), row("Get Info", "getInfo"), row("Rename", "rename"), row("Compress", "compress"),
            row("Duplicate", "duplicate"), row("Make Alias", "makeAlias"), row("Quick Look", "quickLook", [], { hint: "Space" }),
            sep,
            row("Close Window", "closeWindow")
        ],
        edit: [
            row("Undo"), row("Redo"),
            sep,
            row("Cut", "cut", [], { hint: "Ctrl+X" }), row("Copy", "copy", [], { hint: "Ctrl+C" }), row("Paste Item", "paste", [], { hint: "Ctrl+V" }), row("Select All", "selectAll"),
            sep,
            row("Show Clipboard"),
            sep,
            row("Start Dictation…"), row("Emoji & Symbols")
        ],
        view: [
            row("as Icons", "setView", ["icons"], { check: st.view === "icons" }),
            row("as List", "setView", ["list"], { check: st.view === "list" }),
            row("as Columns", "setView", ["columns"], { check: st.view === "columns" }),
            row("as Gallery", "setView", ["gallery"], { check: st.view === "gallery" }),
            sep,
            row("Use Groups"), row("Clean Up"),
            row("Sort by Name", "setSort", ["name"], { check: st.sortKey === "name" }),
            row("Sort by Date Modified", "setSort", ["date"], { check: st.sortKey === "date" }),
            row("Sort by Size", "setSort", ["size"], { check: st.sortKey === "size" }),
            row("Sort by Kind", "setSort", ["kind"], { check: st.sortKey === "kind" }),
            sep,
            row("Show Tab Bar"), row("Show All Tabs"),
            sep,
            row("Hide Sidebar"), row(st.showPreview ? "Hide Preview" : "Show Preview", "togglePreview"),
            sep,
            row("Hide Toolbar"),
            row(st.showPathBar ? "Hide Path Bar" : "Show Path Bar", "togglePathBar"),
            row("Show Status Bar"),
            sep,
            row("Show Hidden Files", "toggleHidden", [], { check: st.showHidden, hint: "Ctrl+H" }),
            row("Customize Toolbar…"),
            sep,
            row("Show View Options"),
            sep,
            { t: "Enter Full Screen", full: true }
        ],
        go: [
            row("Back", "back", [], { hint: "Alt+←" }), row("Forward", "goForward", [], { hint: "Alt+→" }),
            row("Enclosing Folder", "up", [], { hint: "Alt+↑" }),
            sep,
            row("Recents", "goPlace", ["recents"]), row("Trash", "goPlace", ["trash"]),
            row("Documents", "goPlace", ["documents"]), row("Desktop", "goPlace", ["desktop"]),
            row("Downloads", "goPlace", ["downloads"]), row("Home", "goPlace", ["home"]),
            row("Computer", "goPlace", ["computer"]), 
            row("Network"), row("iCloud Drive"),
            row("Applications", "goPlace", ["applications"]), row("Utilities"),
            sep,
            row("Go to Folder…", "goToFolder"), row("Connect to Server…")
        ],
        window: [
            row("Minimize"), { t: "Zoom", full: true },
            sep,
            row("Bring All to Front")
        ],
        help: [
            { t: "macOS Help", url: "https://support.apple.com/guide/mac-help" }
        ]
    })

    Column {
        width: parent.width
        Repeater {
            model: m.menus[m.which] || []
            delegate: MenuRow {
                required property var modelData
                separator: modelData.sep === true
                text: modelData.t || ""
                hint: modelData.hint || ""
                glyph: modelData.check ? "\u{f012c}" : ""
                enabled: modelData.sep === true || modelData.fn !== "" || modelData.open === true || modelData.full === true || modelData.url !== undefined
                onTriggered: {
                    const d = modelData;
                    if (d.open) { Sys.run(["qs", "-p", Quickshell.shellPath("finder.qml")]); m.done(); }
                    else if (d.full) { Sys.hypr("hl.dsp.window.fullscreen()"); m.done(); }
                    else if (d.url) { Sys.run(["xdg-open", d.url]); m.done(); }
                    else m.ipc(d.fn === "goForward" ? "forward" : d.fn, d.args);
                }
            }
        }
    }
}
