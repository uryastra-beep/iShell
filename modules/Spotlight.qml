import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import "../"
import "../components"

// Spotlight (macOS 26/27): a glass search pill that grows into a results list, grouped like macOS
// (Top Hit, Applications, Files, Calculator). Opened by Super (tap), the menu bar's magnifier or
// `qs -p <iShell> ipc call spotlight toggle`.
Scope {
    IpcHandler {
        target: "spotlight"
        function toggle(): void { Sys.toggleSpotlight(); }
    }

    Variants {
        model: Quickshell.screens

        PanelWindow {
            id: w
            required property var modelData
            screen: modelData
            readonly property bool mine: Hyprland.focusedMonitor !== null && Hyprland.monitorFor(w.screen) === Hyprland.focusedMonitor
            visible: (Sys.spotlightOpen && mine) || keep
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "ishell-popup"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: visible && Sys.spotlightOpen ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            property string query: ""
            property int sel: 0
            property var fileHits: []

            // curtain: the results panel rolls down from the field when Spotlight opens and rolls back up
            // before the window goes away (keep holds the window up while it closes)
            property bool keep: false
            property real curtain: Sys.spotlightOpen && rows.length > 0 ? 1 : 0
            Behavior on curtain {
                NumberAnimation { duration: w.curtain > 0 ? 340 : 200; easing.type: w.curtain > 0 ? Easing.OutCubic : Easing.InCubic }
            }
            Timer { id: closeTimer; interval: 210; onTriggered: w.keep = false }
            Connections {
                target: Sys
                function onSpotlightOpenChanged() {
                    if (!Sys.spotlightOpen) { if (w.visible) { w.keep = true; closeTimer.restart(); } }
                    else if (w.keep) { w.keep = false; closeTimer.stop(); w.query = ""; w.sel = 0; w.fileHits = []; }
                }
            }

            onVisibleChanged: if (visible) { query = ""; sel = 0; fileHits = []; }

            function calc(q) {
                if (!/^[\d\s+\-*/().%]+$/.test(q) || !/[+\-*/%]/.test(q)) return null;
                try {
                    const v = Function('"use strict"; return (' + q.replace(/%/g, "/100*") + ")")();
                    return typeof v === "number" && isFinite(v) ? String(Math.round(v * 1e9) / 1e9) : null;
                } catch (e) { return null; }
            }
            // unit conversion: "10 km to mi", "72 f in c", "5 gb to mb"
            readonly property var units: ({
                m: ["len", 1], meter: ["len", 1], meters: ["len", 1], km: ["len", 1000], cm: ["len", 0.01], mm: ["len", 0.001],
                mi: ["len", 1609.344], mile: ["len", 1609.344], miles: ["len", 1609.344], ft: ["len", 0.3048], feet: ["len", 0.3048],
                in: ["len", 0.0254], inch: ["len", 0.0254], inches: ["len", 0.0254], yd: ["len", 0.9144],
                kg: ["mass", 1], g: ["mass", 0.001], lb: ["mass", 0.45359237], lbs: ["mass", 0.45359237], oz: ["mass", 0.028349523],
                l: ["vol", 1], ml: ["vol", 0.001], gal: ["vol", 3.785411784], floz: ["vol", 0.0295735296],
                kmh: ["spd", 1 / 3.6], mph: ["spd", 0.44704], ms: ["spd", 1],
                b: ["data", 1], kb: ["data", 1e3], mb: ["data", 1e6], gb: ["data", 1e9], tb: ["data", 1e12],
                s: ["time", 1], min: ["time", 60], h: ["time", 3600], hr: ["time", 3600], d: ["time", 86400],
                c: ["temp", 0], f: ["temp", 0], k: ["temp", 0]
            })
            function conv(q) {
                const m = /^(-?[\d.]+)\s*°?\s*([a-z]+)\s+(?:to|in|->|as)\s+°?\s*([a-z]+)$/i.exec(q);
                if (!m) return null;
                const v = parseFloat(m[1]), a = m[2].toLowerCase(), b = m[3].toLowerCase();
                const ua = units[a], ub = units[b];
                if (isNaN(v) || !ua || !ub || ua[0] !== ub[0]) return null;
                let r;
                if (ua[0] === "temp") {
                    const c = a === "c" ? v : a === "f" ? (v - 32) * 5 / 9 : v - 273.15;
                    r = b === "c" ? c : b === "f" ? c * 9 / 5 + 32 : c + 273.15;
                } else r = v * ua[1] / ub[1];
                const t = Math.abs(r) >= 1000 ? Math.round(r * 100) / 100 : Math.round(r * 10000) / 10000;
                return { title: t + " " + m[3], sub: m[1] + " " + m[2] + " =" };
            }
            // System Settings panes (ids as in settings.qml)
            readonly property var panes: [
                ["wifi", "Wi-Fi wireless network internet"], ["bluetooth", "Bluetooth"], ["network", "Network ethernet vpn"],
                ["notifications", "Notifications do not disturb focus"], ["sound", "Sound volume output input"], ["battery", "Battery power energy"],
                ["displays", "Displays brightness resolution night shift"], ["keyboard", "Keyboard shortcuts layout"],
                ["dock", "Desktop & Dock menu bar"], ["island", "Dynamic Island"], ["motion", "Blur motion"], ["startup", "Startup Screen"],
                ["plugins", "Plugins"], ["about", "About this PC system info"], ["general", "General software update storage"],
                ["appearance", "Appearance dark mode light accent liquid glass"], ["control", "Control Center"], ["wallpaper", "Wallpaper background"],
                ["language", "Language & Region"]
            ]
            readonly property var paneNames: ({ wifi: "Wi-Fi", bluetooth: "Bluetooth", network: "Network", notifications: "Notifications", sound: "Sound",
                battery: "Battery", displays: "Displays", keyboard: "Keyboard", dock: "Desktop & Dock", island: "Dynamic Island", motion: "Blur motion",
                startup: "Startup Screen", plugins: "Plugins", about: "About", general: "General", appearance: "Appearance", control: "Control Center",
                wallpaper: "Wallpaper", language: "Language & Region" })
            // every result that can be opened, in order; `sel` indexes this list
            readonly property var rows: {
                const q = query.trim().toLowerCase();
                if (q === "") return [];
                const out = [];
                const c = calc(query.trim());
                if (c !== null) out.push({ kind: "calc", title: c, sub: query.trim() + " =", entry: null, path: "" });
                const cv = conv(query.trim());
                if (cv !== null) out.push({ kind: "conv", title: cv.title, sub: cv.sub, entry: null, path: "" });
                const apps = DesktopEntries.applications.values.filter(a => a && !a.noDisplay
                    && ((a.name || "") + " " + (a.genericName || "") + " " + (a.keywords || []).join(" ")).toLowerCase().includes(q));
                apps.sort((a, b) => {
                    const sa = (a.name || "").toLowerCase().startsWith(q) ? 0 : 1, sb = (b.name || "").toLowerCase().startsWith(q) ? 0 : 1;
                    return sa - sb || (a.name || "").localeCompare(b.name || "");
                });
                for (const a of apps.slice(0, 6)) out.push({ kind: "app", title: a.name, sub: a.genericName || "Application", entry: a, path: "" });
                if (q.length >= 2)
                    for (const p of panes.filter(p => p[1].toLowerCase().includes(q)).slice(0, 4))
                        out.push({ kind: "setting", title: paneNames[p[0]], sub: "System Settings", entry: null, path: p[0] });
                for (const f of fileHits) {
                    const i = f.lastIndexOf("/");
                    out.push({ kind: "file", title: f.substring(i + 1), sub: f.substring(0, i).replace(Quickshell.env("HOME"), "~"), entry: null, path: f });
                }
                if (c === null && cv === null && q.length >= 2) out.push({ kind: "web", title: "Search the web for \u201c" + query.trim() + "\u201d", sub: "Web", entry: null, path: query.trim() });
                out.forEach((r, i) => { r.i = i; });
                return out;
            }
            // what the list draws: the results with group headings between them
            readonly property var view: {
                const out = [];
                if (rows.length === 0) return out;
                out.push({ head: "Top Hit" });
                out.push(rows[0]);
                const groups = [["calc", "Calculator"], ["conv", "Conversion"], ["app", "Applications"], ["setting", "System Settings"], ["file", "Documents"], ["web", "Web Suggestions"]];
                for (const g of groups) {
                    const items = rows.slice(1).filter(r => r.kind === g[0]);
                    if (items.length === 0) continue;
                    out.push({ head: g[1] });
                    for (const r of items) out.push(r);
                }
                return out;
            }
            onRowsChanged: sel = Math.max(0, Math.min(sel, rows.length - 1))

            function launch(r) {
                if (!r) return;
                Sys.spotlightOpen = false;
                if (r.kind === "app") r.entry.execute();
                else if (r.kind === "file") Quickshell.execDetached(["xdg-open", r.path]);
                else if (r.kind === "setting") Sys.openSettings(r.path);
                else if (r.kind === "web") Quickshell.execDetached(["xdg-open", "https://duckduckgo.com/?q=" + encodeURIComponent(r.path)]);
                else if (r.kind === "calc" || r.kind === "conv") Quickshell.execDetached(["sh", "-c", "printf %s '" + r.title.split(" ")[0] + "' | wl-copy"]);
            }

            // files: fd, a moment after the last key
            Timer {
                id: debounce
                interval: 160
                onTriggered: {
                    if (w.query.trim().length < 2) { w.fileHits = []; return; }
                    finder.running = false;
                    finder.command = ["fd", "-i", "-a", "--max-results", "5", "--max-depth", "6", w.query.trim(), Quickshell.env("HOME")];
                    finder.running = true;
                }
            }
            Process {
                id: finder
                stdout: StdioCollector { onStreamFinished: w.fileHits = text.split("\n").filter(l => l !== "") }
            }

            // one captured frame of the screen, taken while the panel is not up yet (see PopupLayer)
            ScreencopyView {
                id: snap
                captureSource: w.visible ? w.screen : null
                live: false
                onHasContentChanged: if (hasContent) tex.scheduleUpdate()
                width: w.screen ? w.screen.width : 0
                height: w.screen ? w.screen.height : 0
            }
            ShaderEffectSource { id: tex; sourceItem: snap; hideSource: true; live: false; visible: false }

            MouseArea { anchors.fill: parent; onPressed: Sys.spotlightOpen = false }

            Loader {
                id: host
                active: w.visible
                x: (w.width - 680) / 2
                y: w.height * 0.24
                sourceComponent: Item {
                    id: stack
                    width: 680
                    height: fieldPanel.height + gapY * w.curtain + resPanel.height
                    readonly property real gapY: 12

                    // macOS 27: the search field is its own dark glass pill, the results hang below it as a second piece
                    GlassPanel {
                        id: fieldPanel
                        width: 680; height: 64; pad: 0; radius: 32
                        backdrop: snap.hasContent ? tex : null
                        origin: Qt.vector2d(host.x, host.y)
                        screenSize: Qt.vector2d(w.width, w.height)
                        Rectangle { width: 680; height: 64; radius: 32; color: Qt.rgba(0, 0, 0, 0.34) }
                        Image {
                            x: 22; y: 22; width: 20; height: 20
                            source: Qt.resolvedUrl("../assets/sf/magnifyingglass.svg")
                            sourceSize: Qt.size(40, 40)
                            opacity: 0.7
                        }
                        TextInput {
                            id: field
                            x: 56; y: 0; width: 680 - 56 - 22; height: 64
                            verticalAlignment: TextInput.AlignVCenter
                            color: Theme.fg
                            font.family: Theme.fontFamily
                            font.pixelSize: 24
                            font.weight: Font.Light
                            selectionColor: Theme.blue
                            clip: true
                            focus: true
                            Component.onCompleted: forceActiveFocus()
                            onTextChanged: { w.query = text; w.sel = 0; debounce.restart(); }
                            Keys.onPressed: e => {
                                if (e.key === Qt.Key_Escape) { Sys.spotlightOpen = false; e.accepted = true; }
                                else if (e.key === Qt.Key_Down) { w.sel = Math.min(w.rows.length - 1, w.sel + 1); e.accepted = true; }
                                else if (e.key === Qt.Key_Up) { w.sel = Math.max(0, w.sel - 1); e.accepted = true; }
                                else if (e.key === Qt.Key_Return || e.key === Qt.Key_Enter) { w.launch(w.rows[w.sel]); e.accepted = true; }
                            }
                            Text {
                                visible: field.text === ""
                                height: parent.height; verticalAlignment: Text.AlignVCenter
                                text: "Spotlight Search"
                                color: Qt.rgba(1, 1, 1, 0.45)
                                font: field.font
                            }
                        }
                    }

                    Item {
                        id: curtainClip
                        y: fieldPanel.height + stack.gapY
                        width: 680
                        height: resPanel.height
                        opacity: Math.min(1, w.curtain * 4)
                        clip: true
                        visible: list.count > 0 && w.curtain > 0.001

                    GlassPanel {
                        id: resPanel
                        y: 0
                        width: 680; pad: 8; radius: 28
                        height: implicitHeight * w.curtain   // the glass itself grows out of the search pill
                        backdrop: snap.hasContent ? tex : null
                        origin: Qt.vector2d(host.x, host.y + fieldPanel.height + stack.gapY)
                        screenSize: Qt.vector2d(w.width, w.height)

                        Column {
                            width: parent.width
                            spacing: 6

                            // one chip per kind of result in the list; click one to jump to its first result
                            Row {
                                x: 4; spacing: 6; height: 28
                                Repeater {
                                    model: w.view.filter(r => r.head !== undefined && r.head !== "Top Hit")
                                    delegate: Rectangle {
                                        required property var modelData
                                        height: 26; radius: 13; width: chipTxt.implicitWidth + 22
                                        color: chipHit.containsMouse ? Qt.rgba(1, 1, 1, 0.26) : Qt.rgba(1, 1, 1, 0.14)
                                        Text { id: chipTxt; anchors.centerIn: parent; text: modelData.head
                                               color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 12 }
                                        MouseArea {
                                            id: chipHit; anchors.fill: parent; hoverEnabled: true
                                            onClicked: {
                                                const v = w.view; const k = v.findIndex(r => r.head === modelData.head);
                                                if (k >= 0 && k + 1 < v.length && v[k + 1].i !== undefined) w.sel = v[k + 1].i;
                                            }
                                        }
                                    }
                                }
                            }

                            ListView {
                                id: list
                                width: parent.width
                                height: Math.min(contentHeight, 480)   // taller than this and the list scrolls
                                clip: true
                                interactive: contentHeight > 480
                                boundsBehavior: Flickable.StopAtBounds
                                Connections {
                                    target: w
                                    function onSelChanged() {
                                        const k = w.view.findIndex(r => r.i === w.sel);
                                        if (k >= 0) list.positionViewAtIndex(k, ListView.Contain);
                                    }
                                }
                                model: w.view
                                delegate: Item {
                                    id: row
                                    required property var modelData
                                    readonly property bool isHead: modelData.head !== undefined
                                    width: list.width; height: isHead ? 28 : 52
                                    Text {
                                        visible: row.isHead
                                        x: 12; anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                                        text: row.modelData.head || ""
                                        color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 12; font.weight: Font.DemiBold
                                    }
                                    Rectangle {
                                        visible: !row.isHead
                                        anchors.fill: parent; radius: 16
                                        color: !row.isHead && w.sel === row.modelData.i ? Qt.rgba(1, 1, 1, 0.20) : "transparent"
                                    }
                                    Image {
                                        x: 12; anchors.verticalCenter: parent.verticalCenter
                                        width: 34; height: 34
                                        visible: !row.isHead && row.modelData.kind !== "calc" && row.modelData.kind !== "conv"
                                        source: row.isHead ? "" : row.modelData.kind === "app"
                                            ? Quickshell.iconPath(row.modelData.entry.icon, "application-x-executable")
                                            : row.modelData.kind === "setting" ? Quickshell.iconPath("preferences-system", true)
                                            : row.modelData.kind === "web" ? Quickshell.iconPath("web-browser", true)
                                            : Quickshell.iconPath("text-x-generic", true)
                                        sourceSize: Qt.size(68, 68)
                                        fillMode: Image.PreserveAspectFit
                                    }
                                    Text {
                                        x: 12; width: 34; anchors.verticalCenter: parent.verticalCenter
                                        visible: !row.isHead && (row.modelData.kind === "calc" || row.modelData.kind === "conv")
                                        text: "="; color: Theme.fg; font.pixelSize: 26; horizontalAlignment: Text.AlignHCenter
                                    }
                                    Column {
                                        visible: !row.isHead
                                        anchors { left: parent.left; leftMargin: 56; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
                                        Text {
                                            width: parent.width; text: row.isHead ? "" : row.modelData.title; elide: Text.ElideRight
                                            color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 15; font.weight: Font.Medium
                                        }
                                        Text {
                                            width: parent.width; text: row.isHead ? "" : row.modelData.sub; elide: Text.ElideMiddle
                                            color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 12
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent; hoverEnabled: true
                                        enabled: !row.isHead
                                        onEntered: w.sel = row.modelData.i
                                        onClicked: w.launch(row.modelData)
                                    }
                                }
                            }
                        }
                    }
                    }
                }
            }
        }
    }
}
