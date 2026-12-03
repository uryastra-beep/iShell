//@ pragma UseQApplication
//@ pragma AppId com.ishell.preview
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Pdf
import "apps/mac"

// iShell Preview: real PDF and image viewer (QtQuick.Pdf renders the PDF; images through Qt's decoders).
// Look from the references in ref/user/4,5,6 (macOS 26/27, light and dark through MacStyle): floating thumbnail sidebar,
// glass capsules in the toolbar (zoom, pen, redact/rotate/sign, Markup, Inspector, Share, Search) and the Inspector panel.
//   qs -p ~/Claude/iShell/preview.qml        ishell-preview FILE...  (or "Open With > Preview" in Finder)
ShellRoot {
    id: app

    property var files: []
    property bool openPanel: false
    property int fileIndex: 0
    property bool sidebar: true
    property bool inspector: false
    property bool markupBar: false
    property string markupTool: "text"           // text | rect
    property real imgScale: 1
    property bool imgFit: true
    property real rotation: 0                     // degrees clockwise, view-level (baked in on export)
    property string errorText: ""
    property var meta: ({})
    property string query: ""
    property string inspectorTab: "info"
    readonly property string current: files.length ? files[Math.min(fileIndex, files.length - 1)] : ""
    readonly property string name: current.substring(current.lastIndexOf("/") + 1)
    readonly property string kind: /\.pdf$/i.test(current) ? "pdf" : (current !== "" ? "image" : "none")
    readonly property bool isPdf: kind === "pdf"
    readonly property int pageCount: isPdf && doc.status === PdfDocument.Ready ? doc.pageCount : 0
    readonly property int pageNow: isPdf && pdfView.item ? pdfView.item.currentPage : 0
    readonly property string tools: Quickshell.shellPath("scripts/preview-tools.py")
    readonly property string font: MacStyle.font

    function urlOf(p) { return "file://" + p.split("/").map(encodeURIComponent).join("/"); }
    function open(list) {
        const l = list.filter(x => x !== "");
        if (!l.length) return;
        files = l; fileIndex = 0; loadCurrent();
    }
    readonly property var supportedRe: /\.(pdf|jpe?g|png|webp|gif|bmp|tiff?|svg)$/i
    // files dropped on the window: the ones Preview can show open; the rest get the "not supported" message
    function openDropped(paths) {
        const ok = paths.filter(p => supportedRe.test(p)), bad = paths.filter(p => !supportedRe.test(p));
        if (ok.length) open(ok);
        if (bad.length) {
            const nm = p => p.substring(p.lastIndexOf("/") + 1);
            const kind = p => { const i = nm(p).lastIndexOf("."); return i > 0 ? nm(p).substring(i + 1).toUpperCase() + " file" : "this kind of file"; };
            errorText = bad.length === 1
                ? "The file “" + nm(bad[0]) + "” can’t be opened: Preview does not support " + kind(bad[0]) + "s. It opens PDF documents and images (JPEG, PNG, WebP, GIF, BMP, TIFF, SVG)."
                : bad.length + " files can’t be opened: Preview does not support their type. It opens PDF documents and images (JPEG, PNG, WebP, GIF, BMP, TIFF, SVG).";
        }
    }
    function loadCurrent() {
        errorText = ""; rotation = 0; imgFit = true; imgScale = 1; query = ""; searchIn.text = ""; meta = ({});
        if (current === "") return;
        infoProc.command = ["python3", tools, "info", current];
        infoProc.running = false; infoProc.running = true;
    }
    Process {
        id: infoProc
        stdout: StdioCollector { onStreamFinished: { try { app.meta = JSON.parse(text); } catch (e) { app.meta = ({}); } } }
    }

    // ---- zoom / rotate
    function zoomBy(f) {
        if (isPdf && pdfView.item) { pdfView.item.renderScale = Math.max(0.1, Math.min(10, pdfView.item.renderScale * f)); pdfFit = false; }
        else { imgFit = false; imgScale = Math.max(0.05, Math.min(16, imgScale * f)); }
    }
    property bool pdfFit: true
    function actualSize() { if (isPdf && pdfView.item) { pdfView.item.renderScale = 1; pdfFit = false; } else { imgFit = false; imgScale = 1; } }
    function pdfFitScale(w) { const rot90 = (Math.round(rotation) % 180) !== 0; const m = rot90 ? doc.maxPageHeight : doc.maxPageWidth; return m > 0 ? Math.max(0.1, (w - 48) / m) : 1; }
    function fitView() { if (isPdf && pdfView.item) { pdfView.item.renderScale = pdfFitScale(pdfView.width); pdfFit = true; } else imgFit = true; }
    function rotate(deg) { rotation = (rotation + deg + 360) % 360; }
    readonly property real zoomPercent: isPdf ? (pdfView.item ? pdfView.item.renderScale : 1) : (imgFit ? imgViewer.fitScale : imgScale)

    // ---- export (File > Export As…)
    readonly property var exportFormats: isPdf ? [{ id: "pdf", label: "PDF", ext: "pdf" }, { id: "png", label: "PNG (current page)", ext: "png" }, { id: "jpeg", label: "JPEG (current page)", ext: "jpg" },
                                                 { id: "tiff", label: "TIFF (current page)", ext: "tiff" }]
                                               : [{ id: "png", label: "PNG", ext: "png" }, { id: "jpeg", label: "JPEG", ext: "jpg" }, { id: "tiff", label: "TIFF", ext: "tiff" },
                                                  { id: "webp", label: "WebP", ext: "webp" }, { id: "pdf", label: "PDF", ext: "pdf" }]
    function startExport() {
        if (current === "") return;
        const dir = current.substring(0, current.lastIndexOf("/"));
        const base = name.replace(/\.[^.]+$/, "");
        save.docName = base; save.folder = dir; save.formats = exportFormats; save.formatIndex = 0; save.open = true;
    }
    function doExport(dest, fmt) {
        exportProc.command = ["python3", tools, "export", current, dest, fmt, String(Math.max(1, pageNow + 1)), String(Math.round(rotation))];
        exportProc.running = false; exportProc.running = true;
    }
    Process {
        id: exportProc
        stdout: StdioCollector {
            onStreamFinished: {
                try { const r = JSON.parse(text); if (!r.ok) app.errorText = "The document “" + app.name + "” could not be exported.\n" + r.error; } catch (e) { app.errorText = "The export failed."; }
            }
        }
    }

    IpcHandler {
        target: "preview"
        function open(list: string): void { app.open(list.split("|")); }
        function zoomIn(): void { app.zoomBy(1.25); }
        function zoomOut(): void { app.zoomBy(0.8); }
        function actualSize(): void { app.actualSize(); }
        function fit(): void { app.fitView(); }
        function rotateLeft(): void { app.rotate(-90); }
        function rotateRight(): void { app.rotate(90); }
        function toggleSidebar(): void { app.sidebar = !app.sidebar; }
        function toggleInspector(): void { app.inspector = !app.inspector; }
        function toggleMarkup(): void { app.markupBar = !app.markupBar; }
        function goToPage(n: int): void { if (pdfView.item) pdfView.item.goToPage(n - 1); }
        function find(t: string): void { searchIn.text = t; }
    }

    IpcHandler {   // harness-only (tests/harness): not registered in the normal app
        target: "preview.test"
        enabled: !!Quickshell.env("ISHELL_HARNESS")
        function exportTo(path: string, fmt: string): void { app.doExport(path, fmt); }
        function shot(p: string): void { winRoot.grabToImage(r => r.saveToFile(p)); }
        function dropFiles(list: string): void { app.openDropped(list.split("|")); }
        function state(): string { return JSON.stringify({ file: app.current, kind: app.kind, pages: app.pageCount, page: app.pageNow, zoom: app.zoomPercent, rotation: app.rotation, error: app.errorText, meta: app.meta, search: pdfView.item ? pdfView.item.searchModel.count : -1 }); }
    }

    Process { id: rule; command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.ishell.preview)$\" }, float = true, center = true, size = { 1000, 700 } })"] }
    Component.onCompleted: {
        const env = Quickshell.env("ISHELL_PREVIEW_FILES");
        if (env) open(env.split("|"));
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("ISHELL_HARNESS")) rule.running = true;
    }

    PdfDocument {
        id: doc
        source: app.isPdf ? app.urlOf(app.current) : ""
        onStatusChanged: if (doc.status === PdfDocument.Error) app.errorText = "The document “" + app.name + "” could not be opened. It may be damaged or protected with a password."
    }

    FloatingWindow {
        title: app.name !== "" ? app.name : "Preview"
        implicitWidth: 1000; implicitHeight: 700
        color: MacStyle.window
        visible: true
        onClosed: Qt.quit()

        Item {
            id: winRoot
            anchors.fill: parent
            focus: true
            Rectangle { anchors.fill: parent; color: MacStyle.window; z: -10 }
            Component.onCompleted: forceActiveFocus()

            Timer {   // harness: ISHELL_SHOT=<png>
                interval: parseInt(Quickshell.env("ISHELL_SHOT_DELAY") || "2500"); running: !!Quickshell.env("ISHELL_SHOT")
                onTriggered: {
                    if (Quickshell.env("ISHELL_PREVIEW_INSPECTOR") === "1") app.inspector = true;
                    if (Quickshell.env("ISHELL_PREVIEW_MARKUP") === "1") app.markupBar = true;
                    if (Quickshell.env("ISHELL_PREVIEW_PAGE")) pdfView.item.goToPage(parseInt(Quickshell.env("ISHELL_PREVIEW_PAGE")) - 1);
                    shotDelay.start();
                }
            }
            Timer { id: shotDelay; interval: 900; onTriggered: winRoot.grabToImage(r => { r.saveToFile(Quickshell.env("ISHELL_SHOT")); Qt.quit(); }) }

            Keys.onPressed: e => {
                const ctrl = (e.modifiers & Qt.ControlModifier) !== 0, shift = (e.modifiers & Qt.ShiftModifier) !== 0;
                if (ctrl && (e.key === Qt.Key_Plus || e.key === Qt.Key_Equal)) { app.zoomBy(1.25); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_Minus) { app.zoomBy(0.8); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_0) { app.fitView(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_1) { app.actualSize(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_L) { app.rotate(-90); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_R) { app.rotate(90); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_F) { searchIn.forceActiveFocus(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_I) { app.inspector = !app.inspector; e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_A && app.isPdf && pdfView.item) { pdfView.item.selectAll(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_C && app.isPdf && pdfView.item) { pdfView.item.copySelectionToClipboard(); e.accepted = true; }
                else if (ctrl && shift && e.key === Qt.Key_S) { app.startExport(); e.accepted = true; }
                else if (ctrl && e.key === Qt.Key_W) { Qt.quit(); e.accepted = true; }
                else if (e.key === Qt.Key_PageDown && pdfView.item) { pdfView.item.goToPage(Math.min(app.pageCount - 1, app.pageNow + 1)); e.accepted = true; }
                else if (e.key === Qt.Key_PageUp && pdfView.item) { pdfView.item.goToPage(Math.max(0, app.pageNow - 1)); e.accepted = true; }
                else if (e.key === Qt.Key_Home && pdfView.item) { pdfView.item.goToPage(0); e.accepted = true; }
                else if (e.key === Qt.Key_End && pdfView.item) { pdfView.item.goToPage(app.pageCount - 1); e.accepted = true; }
                else if (e.key === Qt.Key_Escape) { if (searchIn.text !== "") searchIn.text = ""; else if (app.markupBar) app.markupBar = false; e.accepted = true; }
            }

            // ============================================================ sidebar: thumbnails (floating panel)
            Rectangle {
                id: side
                visible: app.sidebar && app.kind !== "none"
                x: 0; y: 0; width: 216; height: parent.height
                color: MacStyle.sidebar
                clip: true
                Rectangle { anchors.right: parent.right; width: 1; height: parent.height; color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.07) : Qt.rgba(0, 0, 0, 0.08) }
                ListView {
                    id: thumbs
                    anchors { fill: parent; topMargin: 52; bottomMargin: 10 }
                    clip: true; spacing: 4; boundsBehavior: Flickable.StopAtBounds
                    model: app.files.length > 1 ? app.files.length : (app.isPdf ? app.pageCount : (app.kind === "image" ? 1 : 0))
                    delegate: Item {
                        id: th
                        required property int index
                        readonly property bool multi: app.files.length > 1
                        readonly property bool selected: multi ? app.fileIndex === index : (app.isPdf ? app.pageNow === index : true)
                        readonly property string src: multi ? app.files[index] : app.current
                        readonly property bool srcPdf: /\.pdf$/i.test(src)
                        width: ListView.view.width; height: card.height + 22
                        Rectangle {   // selected thumbnail: rounded accent plate with the number on it
                            x: 18; width: parent.width - 36; height: parent.height - 2; radius: 8
                            color: th.selected ? MacStyle.accent : "transparent"
                        }
                        Rectangle {
                            id: card
                            x: (parent.width - width) / 2; y: 6
                            width: parent.width - 52
                            height: th.srcPdf && !th.multi ? width * pdfThumb.ratio : (thumbImg.implicitWidth > 0 ? width * thumbImg.implicitHeight / thumbImg.implicitWidth : width * 0.75)
                            color: MacStyle.dark ? "#2c2c2e" : "#ffffff"
                            // skeleton while the page renders
                            Rectangle { anchors.fill: parent; color: MacStyle.field; visible: !(thumbImg.status === Image.Ready || pdfThumb.status === Image.Ready); SequentialAnimation on opacity { running: parent.visible; loops: Animation.Infinite; NumberAnimation { to: 0.4; duration: 700 } NumberAnimation { to: 1; duration: 700 } } }
                            PdfPageImage {
                                id: pdfThumb
                                visible: th.srcPdf && (!th.multi)
                                property real ratio: doc.status === PdfDocument.Ready && !th.multi ? doc.pagePointSize(th.index).height / Math.max(1, doc.pagePointSize(th.index).width) : 1.3
                                anchors.fill: parent
                                document: doc; currentFrame: th.index; asynchronous: true
                            }
                            Image {
                                id: thumbImg
                                visible: !th.srcPdf || th.multi
                                anchors.fill: parent; fillMode: Image.PreserveAspectFit; asynchronous: true; cache: true
                                source: th.srcPdf ? "" : app.urlOf(th.src); sourceSize: Qt.size(300, 300)
                            }
                            Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.14) }
                        }
                        Text {
                            anchors { horizontalCenter: parent.horizontalCenter; top: card.bottom; topMargin: 2 }
                            text: th.multi ? app.files[th.index].substring(app.files[th.index].lastIndexOf("/") + 1) : String(th.index + 1)
                            width: parent.width - 48; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideMiddle
                            color: th.selected ? "white" : MacStyle.dim; font.family: app.font; font.pixelSize: 11; font.weight: th.selected ? Font.DemiBold : Font.Normal
                        }
                        MouseArea { anchors.fill: parent; onClicked: { if (th.multi) { app.fileIndex = th.index; app.loadCurrent(); } else if (app.isPdf && pdfView.item) pdfView.item.goToPage(th.index); } }
                    }
                }
            }

            // ============================================================ toolbar
            Item {
                id: bar
                x: app.sidebar && app.kind !== "none" ? side.x + side.width + 8 : 8
                width: parent.width - x - (app.inspector ? insp.width + 14 : 0); height: 52
                z: 5

                // sidebar toggle (sits at the top right of the sidebar panel, like Preview; next to the window controls when hidden)
                MacCapsule {
                    id: sbToggle
                    x: app.sidebar && app.kind !== "none" ? side.width - width - 8 + (side.x - parent.x) : 76 - parent.x + 8
                    y: 8; width: 56
                    MacIconButton { x: 4; y: 4; width: 48; height: 28; symbol: "sidebar.left"; chevron: true; iconSize: 16; tip: "Sidebar"; onClicked: app.sidebar = !app.sidebar }
                }
                // title: file name over "Page 2 of 4"
                Column {
                    x: (sbToggle.x + sbToggle.width + 14); y: 8; height: 36; spacing: 1
                    width: Math.max(60, rightBar.x - x - 12)
                    Item { width: 1; height: app.isPdf ? 3 : 8 }
                    Text { width: parent.width; elide: Text.ElideRight; text: app.name; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold }
                    Text { visible: app.isPdf || app.kind === "image"; width: parent.width; elide: Text.ElideRight; color: MacStyle.dim; font.family: app.font; font.pixelSize: 11
                        text: app.isPdf ? (searchIn.text !== "" && pdfView.item ? (pdfView.item.searchModel.count + (pdfView.item.searchModel.count === 1 ? " match" : " matches")) : "Page " + (app.pageNow + 1) + " of " + app.pageCount)
                                        : (app.meta.width ? app.meta.width + " × " + app.meta.height + " px" : "") }
                }
                // right side, right to left
                Row {
                    id: rightBar
                    anchors { right: parent.right; rightMargin: 14; top: parent.top; topMargin: 8 }
                    spacing: 8; layoutDirection: Qt.RightToLeft
                    MacCapsule {   // search
                        width: bar.width < 640 && !searchIn.activeFocus && searchIn.text === "" ? 36 : (searchIn.activeFocus || searchIn.text !== "" ? 220 : 176)
                        Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        MacIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: "magnifyingglass"; size: 15; color: MacStyle.dim }
                        TextInput {
                            id: searchIn
                            visible: parent.width > 60 || activeFocus
                            anchors { left: parent.left; leftMargin: 32; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                            enabled: app.isPdf
                            color: MacStyle.text; font.family: app.font; font.pixelSize: 13; clip: true; selectionColor: MacStyle.accent
                            onTextChanged: { app.query = text; }
                            onAccepted: if (pdfView.item) pdfView.item.searchForward()
                            Keys.onEscapePressed: { text = ""; winRoot.forceActiveFocus(); }
                            Text { visible: !searchIn.text; text: "Search"; color: MacStyle.dim; font: searchIn.font }
                        }
                    }
                    MacCapsule {   // Inspector + Share
                        width: 73
                        Rectangle { visible: app.inspector; x: 4; y: 4; width: 28; height: 28; radius: 14; color: MacStyle.accent }
                        MacIconButton { x: 4; y: 4; symbol: "info.circle"; iconSize: 17; selected: false; ink: app.inspector ? "white" : MacStyle.icon; tip: "Inspector"
                            onClicked: app.inspector = !app.inspector }
                        MacIconButton { x: 41; y: 4; symbol: "square.and.arrow.up"; iconSize: 16; tip: "Export as…"; onClicked: app.startExport() }
                    }
                    MacCapsule {   // Markup toggle (circle A)
                        width: 36
                        Rectangle { visible: app.markupBar; anchors.fill: parent; radius: 18; color: MacStyle.accent }
                        MacIconButton { x: 4; y: 4; symbol: "pencil.tip.crop.circle"; iconSize: 18; ink: app.markupBar ? "white" : MacStyle.icon; tip: "Show Markup Toolbar"; onClicked: app.markupBar = !app.markupBar }
                    }
                    MacCapsule {   // redact / rotate / sign
                        visible: bar.width >= 720
                        width: 110
                        MacIconButton { x: 4; y: 4; symbol: "text.redaction"; iconSize: 16; active: false; tip: "Redact" }
                        MacIconButton { x: 40; y: 4; symbol: "rotate.left"; iconSize: 16; tip: "Rotate Left"; onClicked: app.rotate(-90) }
                        MacIconButton { x: 76; y: 4; symbol: "signature"; iconSize: 16; active: false; tip: "Sign" }
                    }
                    MacCapsule {   // highlight pen pull-down
                        visible: bar.width >= 860
                        width: 56
                        MacIconButton { x: 4; y: 4; width: 48; symbol: "pencil.tip.crop.circle"; chevron: false; iconSize: 0; active: false }
                        MacIcon { x: 12; anchors.verticalCenter: parent.verticalCenter; symbol: "highlighter"; size: 16; color: MacStyle.iconDim }
                        MacIcon { x: 36; anchors.verticalCenter: parent.verticalCenter; symbol: "chevron.down"; size: 9; color: MacStyle.iconDim }
                    }
                    MacCapsule {   // zoom out / actual size / zoom in
                        id: zoomCap
                        width: 110
                        MacIconButton { x: 4; y: 4; symbol: "minus.magnifyingglass"; iconSize: 16; tip: "Zoom Out"; onClicked: app.zoomBy(0.8) }
                        MacIconButton { x: 40; y: 4; symbol: "1.magnifyingglass"; iconSize: 16; tip: "Actual Size"; onClicked: app.actualSize() }
                        MacIconButton { x: 76; y: 4; symbol: "plus.magnifyingglass"; iconSize: 16; tip: "Zoom In"; onClicked: app.zoomBy(1.25) }
                    }
                    MacCapsule {   // Open…
                        width: 36
                        MacIconButton { x: 4; y: 4; symbol: "folder"; iconSize: 16; tip: "Open…"; onClicked: app.openPanel = true }
                    }
                }
            }

            // ---- Markup toolbar (second row): selection tools work, annotation tools need a PDF writer and are shown dim
            Item {
                id: markup
                visible: app.markupBar
                x: bar.x; y: 52; width: bar.width; height: 36; z: 5
                Row {
                    x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    MacIconButton { symbol: "character.cursor.ibeam"; selected: app.markupTool === "text"; iconSize: 16; tip: "Text Selection"; ink: app.markupTool === "text" ? MacStyle.accent : MacStyle.icon; onClicked: app.markupTool = "text" }
                    MacIconButton { symbol: "rectangle.dashed"; selected: app.markupTool === "rect"; iconSize: 16; tip: "Rectangular Selection"; ink: app.markupTool === "rect" ? MacStyle.accent : MacStyle.icon; onClicked: app.markupTool = "rect" }
                    Rectangle { width: 1; height: 18; color: MacStyle.sep; anchors.verticalCenter: parent.verticalCenter }
                    MacIconButton { symbol: "pencil.and.scribble"; iconSize: 16; active: false }
                    MacIconButton { symbol: "square.on.circle"; iconSize: 16; active: false; chevron: true }
                    MacIconButton { symbol: "textformat"; iconSize: 16; active: false }
                    MacIconButton { symbol: "signature"; iconSize: 16; active: false; chevron: true }
                    Rectangle { width: 1; height: 18; color: MacStyle.sep; anchors.verticalCenter: parent.verticalCenter }
                    MacIconButton { symbol: "line.3.horizontal"; iconSize: 16; active: false; chevron: true }
                }
            }

            // ============================================================ content
            Item {
                id: content
                x: bar.x; y: 52 + (app.markupBar ? 36 : 0); width: bar.width
                height: parent.height - y - 8
                clip: true

                // empty / unsupported
                Column {
                    visible: app.kind === "none"; z: 2; anchors.centerIn: parent; spacing: 14
                    Text { anchors.horizontalCenter: parent.horizontalCenter; text: "No document"; color: MacStyle.dim; font.family: app.font; font.pixelSize: 15; font.weight: Font.DemiBold }
                    MacPush { anchors.horizontalCenter: parent.horizontalCenter; text: "Open…"; primary: true; onClicked: app.openPanel = true }
                }

                Rectangle { anchors.fill: parent; color: MacStyle.canvas }
                // ---- PDF
                Loader {
                    id: pdfView
                    anchors.fill: parent
                    active: app.isPdf
                    sourceComponent: PdfMultiPageView {
                        id: pv
                        document: doc
                        pageRotation: app.rotation
                        searchString: app.query
                        onWidthChanged: if (app.pdfFit && doc.status === PdfDocument.Ready) renderScale = app.pdfFitScale(width)
                        Connections { target: doc; function onStatusChanged() { if (doc.status === PdfDocument.Ready) { pv.renderScale = app.pdfFitScale(pv.width); app.pdfFit = true; } } }
                        Component.onCompleted: if (doc.status === PdfDocument.Ready) renderScale = app.pdfFitScale(width)
                        // Ctrl + wheel zooms
                        WheelHandler {
                            acceptedModifiers: Qt.ControlModifier
                            onWheel: e => { app.zoomBy(e.angleDelta.y > 0 ? 1.1 : 0.9); }
                        }
                    }
                }
                // skeleton while a PDF opens
                Column {
                    visible: app.isPdf && doc.status === PdfDocument.Loading
                    anchors.horizontalCenter: parent.horizontalCenter; y: 20; spacing: 14
                    Repeater { model: 2; Rectangle { width: Math.min(content.width - 60, 520); height: width * 1.3; color: MacStyle.field; radius: 2
                        SequentialAnimation on opacity { running: true; loops: Animation.Infinite; NumberAnimation { to: 0.4; duration: 700 } NumberAnimation { to: 1; duration: 700 } } } }
                }

                // ---- image
                Flickable {
                    id: imgViewer
                    visible: app.kind === "image"
                    anchors.fill: parent
                    clip: true; boundsBehavior: Flickable.StopAtBounds
                    readonly property bool turned: (Math.round(app.rotation) % 180) !== 0
                    readonly property real iw: img.implicitWidth > 0 ? (turned ? img.implicitHeight : img.implicitWidth) : 1
                    readonly property real ih: img.implicitHeight > 0 ? (turned ? img.implicitWidth : img.implicitHeight) : 1
                    readonly property real fitScale: Math.min(1, (width - 48) / iw, (height - 48) / ih)
                    readonly property real sc: app.imgFit ? fitScale : app.imgScale
                    contentWidth: Math.max(width, iw * sc + 48); contentHeight: Math.max(height, ih * sc + 48)
                    Item {
                        x: (imgViewer.contentWidth - imgViewer.iw * imgViewer.sc) / 2; y: (imgViewer.contentHeight - imgViewer.ih * imgViewer.sc) / 2
                        width: imgViewer.iw * imgViewer.sc; height: imgViewer.ih * imgViewer.sc
                        Rectangle { anchors.fill: parent; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.2) }
                        Image {
                            id: img
                            anchors.centerIn: parent
                            width: imgViewer.turned ? parent.height : parent.width; height: imgViewer.turned ? parent.width : parent.height
                            rotation: app.rotation
                            source: app.kind === "image" ? app.urlOf(app.current) : ""
                            fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true; asynchronous: true
                            autoTransform: true
                            onStatusChanged: if (status === Image.Error) app.errorText = "The document “" + app.name + "” could not be opened."
                        }
                    }
                    MouseArea {   // double click: fit <-> actual size; Ctrl + wheel zoom
                        anchors.fill: parent; z: -1
                        onDoubleClicked: { if (app.imgFit) app.actualSize(); else app.fitView(); }
                        onWheel: wh => { if (wh.modifiers & Qt.ControlModifier) { app.zoomBy(wh.angleDelta.y > 0 ? 1.1 : 0.9); } else wh.accepted = false; }
                    }
                }
            }

            // ============================================================ Inspector (right panel, tabs + grouped rows)
            Rectangle {
                id: insp
                visible: app.inspector
                x: parent.width - width - 8; y: 8; width: 290; height: parent.height - 16
                radius: 20; color: MacStyle.dark ? "#262628" : "#f2f2f4"
                border.width: 1; border.color: MacStyle.capsuleEdge
                z: 6
                clip: true
                MacCapsule {   // tabs
                    x: 12; y: 10; width: parent.width - 24; height: 36
                    color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.07) : "#e7e7ea"; border.width: 0
                    Repeater {
                        model: [{ id: "info", ic: "document" }, { id: "search", ic: "magnifyingglass" }, { id: "lock", ic: "lock" }, { id: "crop", ic: "crop" }, { id: "note", ic: "pencil" }]
                        delegate: Item {
                            required property var modelData
                            required property int index
                            x: 4 + index * ((insp.width - 24 - 8) / 5); y: 4; width: (insp.width - 24 - 8) / 5; height: 28
                            Rectangle { anchors.fill: parent; radius: 14; color: app.inspectorTab === modelData.id ? MacStyle.accent : "transparent" }
                            MacIcon { anchors.centerIn: parent; symbol: modelData.ic; size: 15; color: app.inspectorTab === modelData.id ? "white" : (modelData.id === "info" || modelData.id === "search" ? MacStyle.icon : MacStyle.iconDim) }
                            MouseArea { anchors.fill: parent; enabled: modelData.id === "info" || modelData.id === "search"; onClicked: app.inspectorTab = modelData.id }
                        }
                    }
                }
                Flickable {
                    anchors { fill: parent; topMargin: 56; bottomMargin: 8 }
                    visible: app.inspectorTab === "info"
                    contentHeight: infoCol.height + 16; clip: true; boundsBehavior: Flickable.StopAtBounds
                    Column {
                        id: infoCol
                        x: 12; width: parent.width - 24; spacing: 10
                        Repeater {
                            model: {
                                const m = app.meta, g = [];
                                const row = (k, v) => ({ k: k, v: v === undefined || v === "" ? "–" : String(v) });
                                if (!m.kind) return g;
                                g.push([row("File Name", m.file), row("Document Type", m.type)]);
                                if (m.kind === "pdf") {
                                    g.push([row("PDF Version", m.version), row("Page Count", m.pages), row("Page Size", m.pageSize)]);
                                    g.push([row("Title", m.title), row("Author", m.author), row("Subject", m.subject), row("PDF Producer", m.producer), row("Content Creator", m.creator),
                                            row("Creation Date", m.created ? m.created.replace("T", " at ").replace("Z", "") : ""), row("Modification Date", m.modified ? m.modified.replace("T", " at ").replace("Z", "") : "")]);
                                } else {
                                    g.push([row("Dimensions", m.pageSize), row("Color Space", m.colorSpace), row("Resolution", m.dpi)]);
                                    g.push([row("Make", m.make), row("Model", m.model), row("Date Taken", m.created)]);
                                }
                                return g;
                            }
                            delegate: Rectangle {
                                required property var modelData
                                width: infoCol.width; height: rowsCol.height + 8; radius: 14
                                color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.05) : "#ffffff"
                                Column {
                                    id: rowsCol
                                    x: 12; y: 4; width: parent.width - 24
                                    Repeater {
                                        model: modelData
                                        delegate: Item {
                                            required property var modelData
                                            required property int index
                                            width: rowsCol.width; height: Math.max(34, vtxt.implicitHeight + 16)
                                            Rectangle { visible: index > 0; width: parent.width; height: 1; color: MacStyle.sep; opacity: 0.6 }
                                            Text { x: 0; anchors.verticalCenter: parent.verticalCenter; text: modelData.k; color: MacStyle.text; font.family: app.font; font.pixelSize: 12 }
                                            Text { id: vtxt; anchors { right: parent.right; verticalCenter: parent.verticalCenter } width: parent.width * 0.55; horizontalAlignment: Text.AlignRight
                                                wrapMode: Text.WrapAnywhere; text: modelData.v; color: MacStyle.dim; font.family: app.font; font.pixelSize: 12 }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                // search results tab
                ListView {
                    anchors { fill: parent; topMargin: 56; leftMargin: 12; rightMargin: 12; bottomMargin: 8 }
                    visible: app.inspectorTab === "search"
                    clip: true; spacing: 4
                    model: pdfView.item ? pdfView.item.searchModel : null
                    delegate: Rectangle {
                        required property int index
                        required property int page
                        required property string contextBefore
                        required property string contextAfter
                        width: ListView.view.width; height: 44; radius: 10
                        color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.05) : "#ffffff"
                        Text { x: 10; y: 5; text: "Page " + (page + 1); color: MacStyle.dim; font.family: app.font; font.pixelSize: 10 }
                        Text { x: 10; y: 21; width: parent.width - 20; elide: Text.ElideRight; text: contextBefore + searchIn.text + contextAfter; color: MacStyle.text; font.family: app.font; font.pixelSize: 12 }
                        MouseArea { anchors.fill: parent; onClicked: { pdfView.item.searchModel.currentResult = index; } }
                    }
                    Text { visible: parent.count === 0; anchors.centerIn: parent; text: searchIn.text === "" ? "Type in Search" : "No results"; color: MacStyle.dim; font.family: app.font; font.pixelSize: 13 }
                }
            }

            // ============================================================ drop: files dragged onto the window
            DropArea {
                id: dropIn
                anchors.fill: parent; z: 300
                keys: ["text/uri-list"]
                onDropped: drop => {
                    const ps = drop.urls.map(u => decodeURIComponent(String(u).replace(/^file:\/\//, "")));
                    drop.accept(Qt.CopyAction);
                    app.openDropped(ps);
                }
            }
            Rectangle {   // the blue frame while a drag is over the window
                visible: dropIn.containsDrag; anchors.fill: parent; anchors.margins: 6; z: 301; radius: 12; color: Qt.rgba(0.04, 0.52, 1, 0.08)
                border.width: 3; border.color: MacStyle.accent
            }
            // ============================================================ open
            Shortcut { sequences: ["Ctrl+O"]; onActivated: app.openPanel = true }
            MacOpenPanel {
                shown: app.openPanel
                title: "Open"
                filter: "\\.(pdf|jpe?g|png|webp|gif|bmp|tiff?|svg)$"
                startDir: app.current !== "" ? app.current.substring(0, app.current.lastIndexOf("/")) : ""
                onShownChanged: if (!shown) app.openPanel = false
                onChosen: path => app.open([path])
            }

            // ============================================================ sheets
            MacSavePanel {
                id: save
                heading: "Export As"
                showKeep: false
                onAccepted: (path, format) => app.doExport(path, format)
            }
            MacDialog {
                open: app.errorText !== ""
                icon: "info.circle"
                title: "The operation can’t be completed."
                message: app.errorText
                MacPush { text: "OK"; primary: true; onClicked: app.errorText = "" }
            }
        }
    }
}
