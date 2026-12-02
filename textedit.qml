//@ pragma UseQApplication
//@ pragma AppId com.ishell.textedit
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import IShell.TextKit
import "apps/mac"
import "apps/textedit"

// iShell TextEdit: real text editor. Rich text (RTF / HTML) and plain text, real character and paragraph formatting through the
// IShell.TextKit plugin (lib/ishell-textkit), atomic saves, undo / redo, find & replace, word count.
// Look from ref/user/7,8,9 (macOS 26/27 TextEdit, light and dark through MacStyle).
//   ishell-textedit [FILE]   (sets QT_FONT_DPI=72 so 12 pt text is 12 px like on the Mac, and builds the plugin on first use)
ShellRoot {
    id: app

    property string filePath: ""
    property bool rich: true
    property bool dirty: false
    property bool loading: false
    property bool showRuler: true
    property bool findOpen: false
    property bool replaceOpen: false
    property bool propsOpen: false
    property bool openPanel: false
    property string openDir: Quickshell.env("HOME")
    property var openEntries: []
    property string pendingAction: ""            // what to do after the unsaved-changes sheet
    property var dialog: ({ kind: "" })
    property string popup: ""                    // font | face | size | color | list | spacing
    property real popupX: 0
    readonly property string home: Quickshell.env("HOME")
    readonly property string io: Quickshell.shellPath("scripts/textedit-io.py")
    readonly property string docName: filePath !== "" ? filePath.substring(filePath.lastIndexOf("/") + 1) : "Untitled"
    readonly property string windowTitle: docName + (dirty ? " — Edited" : "")
    readonly property string font: MacStyle.font
    readonly property string recoveryDir: (Quickshell.env("XDG_DATA_HOME") || home + "/.local/share") + "/ishell/textedit-recovery"

    // ---------------------------------------------------------------- documents
    function setContent(kind, content) {
        loading = true;
        rich = kind !== "text";
        te.textFormat = rich ? TextEdit.RichText : TextEdit.PlainText;
        te.text = content;
        if (!rich) te.font.family = "monospace";
        loading = false; dirty = false;
        te.cursorPosition = 0;
    }
    function openFile(p) {
        readProc.path = p;
        readProc.command = ["python3", io, "read", p];
        readProc.running = false; readProc.running = true;
    }
    Process {
        id: readProc
        property string path: ""
        stdout: StdioCollector {
            onStreamFinished: {
                let r = ({});
                try { r = JSON.parse(text); } catch (e) { r = { ok: false, error: "The document could not be read." }; }
                if (!r.ok) { app.dialog = { kind: "alert", title: "The document “" + readProc.path.substring(readProc.path.lastIndexOf("/") + 1) + "” could not be opened.", message: r.error }; return; }
                app.filePath = readProc.path;
                app.setContent(r.kind, r.content);
            }
        }
    }
    // Plain text comes first: a rich document saved as .txt keeps its formatting only on screen; RTF (or HTML) keeps it in the file
    readonly property var formats: rich ? [{ id: "text", label: "Plain Text (.txt): formatting stays on screen only", ext: "txt" }, { id: "rtf", label: "Rich Text (.rtf): keeps formatting", ext: "rtf" }, { id: "html", label: "HTML (.html): keeps formatting", ext: "html" }]
                                         : [{ id: "text", label: "Plain Text Document", ext: "txt" }]
    function kindOfPath(p) { return /\.rtf$/i.test(p) ? "rtf" : (/\.html?$/i.test(p) ? "html" : "text"); }
    function content(kind) { return kind === "text" ? (rich ? te.getText(0, te.length) : te.text) : (rich ? fmt.toHtml() : te.text); }
    function writeTo(path, kind, after) {
        writeProc.path = path; writeProc.after = after || "";
        writeProc.command = ["python3", io, "write", path, kind];
        writeProc.stdinEnabled = true;
        writeProc.running = false; writeProc.running = true;
        writeProc.write(content(kind));
        writeProc.stdinEnabled = false;
    }
    Process {
        id: writeProc
        property string path: ""
        property string after: ""
        stdinEnabled: true
        stdout: StdioCollector {
            onStreamFinished: {
                let r = ({}); try { r = JSON.parse(text); } catch (e) { r = { ok: false, error: "The document could not be saved." }; }
                if (!r.ok) { app.dialog = { kind: "alert", title: "The document “" + app.docName + "” could not be saved.", message: r.error }; app.pendingAction = ""; return; }
                app.filePath = writeProc.path; app.dirty = false; app.discardRecovery();
                const a = app.pendingAction; app.pendingAction = "";
                if (a === "close") Qt.quit(); else if (a === "new") app.spawnNew(); else if (a === "open") app.openPanel = true;
            }
        }
    }
    function save() {
        if (filePath === "") { saveAs(); return; }
        const k = kindOfPath(filePath);
        writeTo(filePath, rich ? (k === "html" ? "html" : k === "rtf" ? "rtf" : "text") : "text");
    }
    property bool wantRtf: false
    function saveAsRtf() { wantRtf = true; saveAs(); }
    readonly property bool savesPlain: rich && (filePath === "" || kindOfPath(filePath) === "text")
    function saveAs() {
        const dir = filePath !== "" ? filePath.substring(0, filePath.lastIndexOf("/")) : MacDirs.documents;
        sheet.docName = filePath !== "" ? docName.replace(/\.[^.]+$/, "") : "Untitled";
        sheet.folder = dir; sheet.formats = formats;
        const k = kindOfPath(filePath);
        sheet.formatIndex = !rich ? 0 : (k === "rtf" || (wantRtf && filePath === "") ? 1 : k === "html" ? 2 : 0);
        wantRtf = false; sheet.open = true;
    }
    // files dropped on the window: text documents open (in this window if it is an empty untitled one, else in a new window, like
    // macOS); anything else gets the "can't open" message. The type is read from the file itself (`file --mime-type`), not its name.
    function openDropped(paths) {
        classProc.command = ["sh", "-c", "for f in \"$@\"; do printf '%s\\t%s\\n' \"$(file -b --mime-type -- \"$f\")\" \"$f\"; done", "sh"].concat(paths);
        classProc.running = false; classProc.running = true;
    }
    readonly property var textMimes: ["application/json", "application/xml", "application/rtf", "application/x-subrip", "application/javascript", "application/x-shellscript", "application/x-desktop", "inode/x-empty"]
    Process {
        id: classProc
        stdout: StdioCollector {
            onStreamFinished: {
                const ok = [], bad = [];
                for (const line of text.split("\n")) {
                    if (line === "") continue;
                    const i = line.indexOf("\t"), mime = line.substring(0, i), path = line.substring(i + 1);
                    if (/^text\//.test(mime) || app.textMimes.indexOf(mime) >= 0) ok.push(path); else bad.push({ path: path, mime: mime });
                }
                for (let k = 0; k < ok.length; k++) {
                    if (k === 0 && app.filePath === "" && !app.dirty && te.length === 0) app.openFile(ok[k]); else app.spawnNew(ok[k]);
                }
                if (bad.length) {
                    const nm = p => p.substring(p.lastIndexOf("/") + 1);
                    const kind = b => b.mime === "inode/directory" ? "folder" : (b.mime.split("/")[1] || b.mime).replace(/^x-/, "") + " file";
                    app.dialog = { kind: "alert",
                        title: bad.length === 1 ? "The document “" + nm(bad[0].path) + "” could not be opened." : bad.length + " documents could not be opened.",
                        message: bad.length === 1 ? "TextEdit cannot open files in the “" + kind(bad[0]) + "” format. It opens plain text, Markdown, RTF and HTML documents."
                                                  : "TextEdit cannot open these types of file. It opens plain text, Markdown, RTF and HTML documents." };
                }
            }
        }
    }
    function spawnNew(p) { Quickshell.execDetached([Quickshell.shellPath("scripts/ishell-textedit")].concat(p ? [p] : [])); }
    function guard(action) {          // close / new / open with unsaved changes: Save / Cancel / Don't Save
        if (!dirty) { run(action); return; }
        pendingAction = action;
        dialog = { kind: "unsaved" };
    }
    function run(action) { if (action === "close") Qt.quit(); else if (action === "new") spawnNew(); else if (action === "open") openPanel = true; }
    function toPlain() {
        if (!rich) return;
        dialog = { kind: "confirmPlain" };
    }
    function doPlain() {
        const t = te.getText(0, te.length);
        loading = true; rich = false; te.textFormat = TextEdit.PlainText; te.text = t; te.font.family = "monospace"; loading = false; dirty = true;
        if (filePath !== "" && kindOfPath(filePath) !== "text") filePath = "";    // becomes a new plain-text document
    }
    function toRich() {
        if (rich) return;
        const t = te.text;
        loading = true; rich = true; te.textFormat = TextEdit.RichText; te.text = "<p style=\"margin:0\">" + t.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/\n/g, "</p><p style=\"margin:0\">") + "</p>"; loading = false; dirty = true;
    }

    // recovery: the shell closes the window from its title bar without asking us, so unsaved text is kept in a draft file
    FileView { id: recovery; path: app.recoveryDir + "/draft-" + Quickshell.processId + ".json"; blockWrites: true; printErrors: false; atomicWrites: true }
    Timer {
        interval: 4000; repeat: true; running: app.dirty
        onTriggered: recovery.setText(JSON.stringify({ file: app.filePath, rich: app.rich, html: app.content(app.rich ? "html" : "text"), when: Date.now() }))
    }
    function discardRecovery() { Quickshell.execDetached(["rm", "-f", recoveryDir + "/draft-" + Quickshell.processId + ".json"]); }

    // ---------------------------------------------------------------- find & replace
    property string findText: ""
    property string replText: ""
    property bool ignoreCase: true
    property string findInfo: ""
    function plainDoc() { return te.getText(0, te.length); }
    function findNext(back) {
        if (findText === "") return;
        const t = plainDoc(), q = ignoreCase ? findText.toLowerCase() : findText, h = ignoreCase ? t.toLowerCase() : t;
        let i = -1;
        if (!back) { i = h.indexOf(q, te.selectionEnd); if (i < 0) i = h.indexOf(q, 0); }
        else { i = h.lastIndexOf(q, Math.max(0, te.selectionStart - 1)); if (i < 0 || (i >= te.selectionStart && te.selectionStart > 0)) i = h.lastIndexOf(q); }
        if (i < 0) { findInfo = "Not found"; return; }
        findInfo = ""; te.select(i, i + q.length);
    }
    function esc(s) { return rich ? s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;") : s; }
    function replaceOne() {
        if (te.selectionEnd > te.selectionStart && plainDoc().substring(te.selectionStart, te.selectionEnd).toLowerCase() === (ignoreCase ? findText.toLowerCase() : findText)) {
            const s = te.selectionStart; fmt.replaceText(s, te.selectionEnd, replText); te.cursorPosition = s + replText.length;
        }
        findNext(false);
    }
    function replaceAll() {
        if (findText === "") return;
        const q = ignoreCase ? findText.toLowerCase() : findText;
        let t = plainDoc(), h = ignoreCase ? t.toLowerCase() : t, n = 0, pos = [];
        for (let i = h.indexOf(q); i >= 0; i = h.indexOf(q, i + q.length)) pos.push(i);
        for (let k = pos.length - 1; k >= 0; k--) { fmt.replaceText(pos[k], pos[k] + q.length, replText); n++; }
        findInfo = n + (n === 1 ? " replacement" : " replacements");
    }

    // ---------------------------------------------------------------- open panel (folder list)
    function listDir(d) {
        openDir = d;
        lsProc.command = ["python3", Quickshell.shellPath("scripts/desktop-items.py"), d, "0"];
        lsProc.running = false; lsProc.running = true;
    }
    Process { id: lsProc; stdout: StdioCollector { onStreamFinished: { try { app.openEntries = JSON.parse(text); } catch (e) { app.openEntries = []; } } } }
    onOpenPanelChanged: if (openPanel) listDir(filePath !== "" ? filePath.substring(0, filePath.lastIndexOf("/")) : MacDirs.documents)

    IpcHandler {
        target: "textedit"
        function open(p: string): void { app.openFile(p); }
        function save(): void { app.save(); }
        function find(t: string): void { app.findOpen = true; app.findText = t; app.findNext(false); }
        function bold(): void { fmt.setBold(!fmt.bold); }
        function italic(): void { fmt.setItalic(!fmt.italic); }
        function underline(): void { fmt.setUnderline(!fmt.underline); }
        function align(a: string): void { fmt.setAlignment(a === "center" ? 4 : a === "right" ? 2 : a === "justify" ? 8 : 1); }
        function bullets(): void { fmt.setListStyle(fmt.listStyle === 1 ? 0 : 1); }
        function font(f: string, size: int): void { fmt.setFontFamily(f); fmt.setFontSize(size); }
        function undo(): void { te.undo(); }
        function redo(): void { te.redo(); }
        function plain(): void { app.doPlain(); }
        function closeWindow(): void { app.guard("close"); }
    }
    IpcHandler {   // harness-only (tests/harness): not registered in the normal app
        target: "textedit.test"
        enabled: !!Quickshell.env("ISHELL_HARNESS")
        function saveTo(p: string, kind: string): void { app.writeTo(p, kind); }
        function replaceAll(a: string, b: string): void { app.findText = a; app.replText = b; app.replaceAll(); }
        function selectRange(a: int, b: int): void { te.select(a, b); }
        function setText(t: string): void { te.text = t; }
        function typeText(t: string): void { fmt.replaceText(te.cursorPosition, te.cursorPosition, t); }
        function confirmChoice(c: string): void { app.choose(c); }
        function shot(p: string): void { winRoot.grabToImage(r => r.saveToFile(p)); }
        function dropFiles(list: string): void { app.openDropped(list.split("|")); }
        function state(): string {
            return JSON.stringify({ file: app.filePath, title: app.windowTitle, dirty: app.dirty, rich: app.rich, text: te.getText(0, te.length), len: te.length, bold: fmt.bold, italic: fmt.italic,
                underline: fmt.underline, strike: fmt.strike, family: fmt.fontFamily, size: fmt.fontSize, align: fmt.alignment, list: fmt.listStyle, lh: fmt.lineHeight, words: fmt.wordCount(),
                canUndo: te.canUndo, dialog: app.dialog.kind, sel: [te.selectionStart, te.selectionEnd], html: app.rich ? fmt.toHtml().replace(/\s+/g, " ").slice(-700) : "" });
        }
    }
    function choose(c) {
        const a = pendingAction;
        dialog = ({ kind: "" });
        if (c === "save") save();
        else if (c === "discard") { pendingAction = ""; discardRecovery(); dirty = false; run(a); }
        else pendingAction = "";
    }

    Process { id: rule; command: ["hyprctl", "eval", "hl.window_rule({ match = { class = \"^(com.ishell.textedit)$\" }, float = true, center = true, size = { 720, 560 } })"] }
    Component.onCompleted: {
        const f = Quickshell.env("ISHELL_TEXTEDIT_FILE");
        if (f) openFile(f);
        else te.text = "";   // a new document is rich (formatting works), but it saves as plain text by default (see formats)
        if (Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") && !Quickshell.env("ISHELL_HARNESS")) rule.running = true;
    }

    FloatingWindow {
        title: app.windowTitle
        implicitWidth: 720; implicitHeight: 560
        color: MacStyle.window
        visible: true
        onClosed: { if (app.dirty) recovery.setText(JSON.stringify({ file: app.filePath, rich: app.rich, html: app.content(app.rich ? "html" : "text"), when: Date.now() })); Qt.quit(); }

        Item {
            id: winRoot
            anchors.fill: parent
            focus: false
            Rectangle { anchors.fill: parent; color: MacStyle.window; z: -10 }
            // the shell draws the real title bar; in the screen harness this strip stands in for it so the capture can be compared with the references
            Rectangle {
                visible: !!Quickshell.env("ISHELL_HARNESS"); z: 50; width: parent.width; height: 38; color: MacStyle.dark ? "#2a2a2c" : "#f1f1f1"
                Row { x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8; Repeater { model: ["#ff5f57", "#febc2e", "#28c840"]; Rectangle { required property string modelData; width: 12; height: 12; radius: 6; color: modelData } } }
                Text { x: 80; anchors.verticalCenter: parent.verticalCenter; text: app.docName; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.DemiBold
                    Text { visible: app.dirty; anchors { left: parent.right; leftMargin: 4; verticalCenter: parent.verticalCenter } text: "— Edited"; color: MacStyle.dim; font.family: app.font; font.pixelSize: 13 } }
            }
            readonly property real barTop: !!Quickshell.env("ISHELL_HARNESS") ? 38 : 0
            readonly property real top0: barTop + 40   // below the file bar (Open, Save)

            // ============================================================ file bar: Open and Save buttons
            Item {
                id: fileBar
                y: winRoot.barTop; width: parent.width; height: 40
                z: 20
                Row {   // a rich document that will be saved as .txt: say so, and offer RTF
                    visible: app.savesPlain && app.rich
                    x: 14 + 196 + 12; anchors.verticalCenter: parent.verticalCenter; spacing: 6
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Saves as plain text, formatting is not saved."
                           color: MacStyle.dim; font.family: app.font; font.pixelSize: 12 }
                    Text { anchors.verticalCenter: parent.verticalCenter; text: "Save as RTF…"; color: MacStyle.accent; font.family: app.font; font.pixelSize: 12; font.weight: Font.DemiBold
                           MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: app.saveAsRtf() } }
                }
                MacCapsule {
                    x: 14; y: 4; width: 196
                    Item {
                        id: openBtn
                        x: 4; y: 4; width: 92; height: 28
                        Rectangle { anchors.fill: parent; radius: 14; color: openMa.pressed ? MacStyle.capsuleHover : openMa.containsMouse ? MacStyle.capsuleHover : "transparent" }
                        MacIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: "folder"; size: 15; color: MacStyle.icon }
                        Text { x: 32; anchors.verticalCenter: parent.verticalCenter; text: "Open"; color: MacStyle.text; font.family: app.font; font.pixelSize: 13 }
                        MouseArea { id: openMa; anchors.fill: parent; hoverEnabled: true; onClicked: app.guard("open") }
                    }
                    Rectangle { x: 98; y: 9; width: 1; height: 18; color: MacStyle.capsuleEdge }
                    Item {
                        id: saveBtn
                        x: 100; y: 4; width: 92; height: 28
                        Rectangle { anchors.fill: parent; radius: 14; color: saveMa.pressed ? MacStyle.capsuleHover : saveMa.containsMouse ? MacStyle.capsuleHover : "transparent" }
                        MacIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: "square.and.arrow.down"; size: 15; color: app.dirty ? MacStyle.accent : MacStyle.icon }
                        Text { x: 32; anchors.verticalCenter: parent.verticalCenter; text: "Save"; color: app.dirty ? MacStyle.accent : MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: app.dirty ? Font.DemiBold : Font.Normal }
                        MouseArea { id: saveMa; anchors.fill: parent; hoverEnabled: true; onClicked: app.save() }
                    }
                }
            }

            Timer {   // harness: ISHELL_SHOT=<png>
                interval: parseInt(Quickshell.env("ISHELL_SHOT_DELAY") || "1500"); running: !!Quickshell.env("ISHELL_SHOT")
                onTriggered: {
                    const t = Quickshell.env("ISHELL_TEXTEDIT_TEXT");
                    if (t) { te.insert(te.length, t); te.select(0, te.length); fmt.setBold(false); te.select(0, 0); }
                    if (Quickshell.env("ISHELL_TEXTEDIT_SELECT") === "1") te.selectAll();
                    if (Quickshell.env("ISHELL_TEXTEDIT_FIND")) { app.findOpen = true; app.replaceOpen = true; app.findText = Quickshell.env("ISHELL_TEXTEDIT_FIND"); }
                    if (Quickshell.env("ISHELL_TEXTEDIT_SAVE") === "1") app.saveAs();
                    if (Quickshell.env("ISHELL_TEXTEDIT_POPUP")) { app.popup = Quickshell.env("ISHELL_TEXTEDIT_POPUP"); app.popupX = 150; }
                    sd.start();
                }
            }
            Timer { id: sd; interval: 700; onTriggered: winRoot.grabToImage(r => { r.saveToFile(Quickshell.env("ISHELL_SHOT")); Qt.quit(); }) }

            Shortcut { sequences: ["Ctrl+S"]; onActivated: app.save() }
            Shortcut { sequences: ["Ctrl+Shift+S"]; onActivated: app.saveAs() }
            Shortcut { sequences: ["Ctrl+O"]; onActivated: app.guard("open") }
            Shortcut { sequences: ["Ctrl+N"]; onActivated: app.spawnNew() }
            Shortcut { sequences: ["Ctrl+W"]; onActivated: app.guard("close") }
            Shortcut { sequences: ["Ctrl+B"]; onActivated: if (app.rich) fmt.setBold(!fmt.bold) }
            Shortcut { sequences: ["Ctrl+I"]; onActivated: if (app.rich) fmt.setItalic(!fmt.italic) }
            Shortcut { sequences: ["Ctrl+U"]; onActivated: if (app.rich) fmt.setUnderline(!fmt.underline) }
            Shortcut { sequences: ["Ctrl+F"]; onActivated: { app.findOpen = true; findIn.forceActiveFocus(); findIn.selectAll(); } }
            Shortcut { sequences: ["Ctrl+G"]; onActivated: app.findNext(false) }
            Shortcut { sequences: ["Ctrl+Shift+G"]; onActivated: app.findNext(true) }
            Shortcut { sequences: ["Ctrl+Shift+T"]; onActivated: app.rich ? app.toPlain() : app.toRich() }
            Shortcut { sequences: ["Ctrl+R"]; onActivated: app.showRuler = !app.showRuler }
            Shortcut { sequences: ["Ctrl+Alt+P"]; onActivated: app.propsOpen = !app.propsOpen }
            Shortcut { sequences: ["Ctrl+Shift+Z"]; onActivated: te.redo() }
            Shortcut { sequences: ["Ctrl+L"]; onActivated: if (app.rich) fmt.setAlignment(1) }
            Shortcut { sequences: ["Ctrl+E"]; onActivated: if (app.rich) fmt.setAlignment(4) }
            Shortcut { sequences: ["Ctrl+J"]; onActivated: if (app.rich) fmt.setAlignment(8) }
            Shortcut { sequences: ["Ctrl+Plus", "Ctrl+="]; onActivated: if (app.rich) fmt.setFontSize(fmt.fontSize + 1) }
            Shortcut { sequences: ["Ctrl+-"]; onActivated: if (app.rich) fmt.setFontSize(fmt.fontSize - 1) }
            Shortcut { sequences: ["Escape"]; onActivated: { if (app.popup !== "") app.popup = ""; else if (app.findOpen) { app.findOpen = false; te.forceActiveFocus(); } } }

            TextFormatter {
                id: fmt
                document: te.textDocument
                selectionStart: te.selectionStart
                selectionEnd: te.selectionEnd
                cursorPosition: te.cursorPosition
            }

            // ============================================================ format bar (rich text only)
            Item {
                id: fbar
                // always drawn: in a plain-text document (the default for a new one) it is only for looks, dimmed and inert
                enabled: app.rich; opacity: app.rich ? 1 : 0.5
                y: winRoot.top0; width: parent.width; height: 42
                Row {
                    x: 14; anchors.verticalCenter: parent.verticalCenter; spacing: 8
                    TESeg {   // B I U S
                        items: [{ label: "B", on: fmt.bold }, { label: "I", on: fmt.italic }, { label: "U", on: fmt.underline }, { label: "S", on: fmt.strike }]
                        onToggled: i => { if (i === 0) fmt.setBold(!fmt.bold); else if (i === 1) fmt.setItalic(!fmt.italic); else if (i === 2) fmt.setUnderline(!fmt.underline); else fmt.setStrike(!fmt.strike); te.forceActiveFocus(); }
                    }
                    Rectangle {   // text colour well
                        width: 22; height: 22; radius: 5; color: fmt.color.valid ? fmt.color : (MacStyle.dark ? "#ffffff" : "#000000"); border.width: 1; border.color: MacStyle.capsuleEdge
                        MouseArea { anchors.fill: parent; onClicked: { app.popupX = parent.mapToItem(winRoot, 0, 0).x; app.popup = app.popup === "color" ? "" : "color"; } }
                    }
                    Item {   // reset formatting colour (the "A with a cross" of the bar)
                        width: 22; height: 22
                        MacIcon { anchors.centerIn: parent; symbol: "textformat"; size: 14; color: MacStyle.dim }
                        Rectangle { anchors.centerIn: parent; width: 16; height: 1.5; rotation: -45; color: MacStyle.danger }
                        MouseArea { anchors.fill: parent; onClicked: { fmt.setColor(MacStyle.dark ? "#f2f2f7" : "#000000"); te.forceActiveFocus(); } }
                    }
                    TEPill { id: famPill; width: 112; text: fmt.fontFamily; onClicked: { app.popupX = mapToItem(winRoot, 0, 0).x; app.popup = app.popup === "font" ? "" : "font"; } }
                    TEPill { id: facePill; width: 92; text: fmt.bold && fmt.italic ? "Bold Italic" : fmt.bold ? "Bold" : fmt.italic ? "Italic" : "Regular"; onClicked: { app.popupX = mapToItem(winRoot, 0, 0).x; app.popup = app.popup === "face" ? "" : "face"; } }
                    Row {   // size field + blue chevron
                        spacing: 3; height: 22
                        Rectangle {
                            width: 36; height: 22; radius: 6; color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.10) : "#ffffff"; border.width: sizeIn.activeFocus ? 2 : 1; border.color: sizeIn.activeFocus ? MacStyle.accent : MacStyle.capsuleEdge
                            TextInput {
                                id: sizeIn
                                anchors { fill: parent; leftMargin: 2; rightMargin: 2 }
                                horizontalAlignment: TextInput.AlignHCenter; verticalAlignment: TextInput.AlignVCenter
                                text: String(Math.round(fmt.fontSize * 10) / 10); color: MacStyle.text; font.family: app.font; font.pixelSize: 12
                                selectionColor: MacStyle.accent; validator: DoubleValidator { bottom: 1; top: 999 }
                                onActiveFocusChanged: if (!activeFocus) text = String(Math.round(fmt.fontSize * 10) / 10)
                                onAccepted: { fmt.setFontSize(parseFloat(text)); te.forceActiveFocus(); }
                            }
                        }
                        Rectangle {
                            width: 22; height: 22; radius: 6; color: MacStyle.accent
                            MacIcon { anchors.centerIn: parent; symbol: "chevron.down"; size: 9; color: "white" }
                            MouseArea { anchors.fill: parent; onClicked: { app.popupX = parent.mapToItem(winRoot, 0, 0).x - 14; app.popup = app.popup === "size" ? "" : "size"; } }
                        }
                    }
                    TESeg {   // alignment
                        accentSelected: true
                        items: [{ ic: "text.alignleft", on: fmt.alignment === 1 }, { ic: "text.aligncenter", on: fmt.alignment === 4 }, { ic: "text.alignright", on: fmt.alignment === 2 }, { ic: "text.justify", on: fmt.alignment === 8 }]
                        onToggled: i => { fmt.setAlignment([1, 4, 2, 8][i]); te.forceActiveFocus(); }
                    }
                    TEPill { width: 52; symbol: fmt.listStyle === 2 ? "list.number" : "list.bullet"; stepper: false; text: ""; onClicked: { app.popupX = mapToItem(winRoot, 0, 0).x; app.popup = app.popup === "list" ? "" : "list"; } }
                    TEPill { width: 58; text: (Math.round(fmt.lineHeight * 100) / 100).toFixed(1); onClicked: { app.popupX = mapToItem(winRoot, 0, 0).x; app.popup = app.popup === "spacing" ? "" : "spacing"; } }
                }
            }

            // ============================================================ ruler
            TERuler {
                id: ruler
                visible: app.showRuler
                enabled: app.rich; opacity: app.rich ? 1 : 0.5
                y: fbar.y + fbar.height; width: parent.width
                origin: 6; textWidth: parent.width - 12 - 14
            }

            // ============================================================ find bar
            Rectangle {
                id: findBar
                visible: app.findOpen
                y: (ruler.visible ? ruler.y + ruler.height : fbar.y + fbar.height); width: parent.width; height: app.findOpen ? (app.replaceOpen ? 66 : 38) : 0
                color: MacStyle.dark ? "#262626" : "#f6f6f6"
                Rectangle { anchors { left: parent.left; right: parent.right; bottom: parent.bottom } height: 1; color: MacStyle.sep }
                Column {
                    x: 12; y: 6; spacing: 6
                    Row {
                        spacing: 8; height: 26
                        Rectangle {
                            width: 230; height: 26; radius: 13; color: MacStyle.field; border.width: findIn.activeFocus ? 2 : 0; border.color: Qt.rgba(0, 0.48, 1, 0.5)
                            MacIcon { x: 8; anchors.verticalCenter: parent.verticalCenter; symbol: "magnifyingglass"; size: 13; color: MacStyle.dim }
                            TextInput { id: findIn; anchors { fill: parent; leftMargin: 28; rightMargin: 10 } verticalAlignment: TextInput.AlignVCenter; clip: true
                                text: app.findText; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; selectionColor: MacStyle.accent
                                onTextChanged: { app.findText = text; app.findInfo = ""; }
                                onAccepted: app.findNext(false)
                                Text { visible: !findIn.text; text: "Find"; color: MacStyle.dim; font: findIn.font } }
                        }
                        MacPush { text: "Previous"; width: 72; height: 26; onClicked: app.findNext(true) }
                        MacPush { text: "Next"; width: 60; height: 26; onClicked: app.findNext(false) }
                        MacPush { text: app.replaceOpen ? "Hide Replace" : "Replace…"; width: 92; height: 26; onClicked: app.replaceOpen = !app.replaceOpen }
                        Row {
                            spacing: 6; anchors.verticalCenter: parent.verticalCenter
                            Rectangle { width: 16; height: 16; radius: 4; anchors.verticalCenter: parent.verticalCenter; color: app.ignoreCase ? MacStyle.accent : "transparent"; border.width: app.ignoreCase ? 0 : 1; border.color: MacStyle.dim
                                MacIcon { visible: app.ignoreCase; anchors.centerIn: parent; symbol: "checkmark"; size: 10; color: "white" }
                                MouseArea { anchors.fill: parent; onClicked: app.ignoreCase = !app.ignoreCase } }
                            Text { text: "Ignore Case"; color: MacStyle.text; font.family: app.font; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                        }
                        Text { text: app.findInfo; color: MacStyle.dim; font.family: app.font; font.pixelSize: 12; anchors.verticalCenter: parent.verticalCenter }
                    }
                    Row {
                        visible: app.replaceOpen; spacing: 8; height: 26
                        Rectangle {
                            width: 230; height: 26; radius: 13; color: MacStyle.field; border.width: replIn.activeFocus ? 2 : 0; border.color: Qt.rgba(0, 0.48, 1, 0.5)
                            TextInput { id: replIn; anchors { fill: parent; leftMargin: 12; rightMargin: 10 } verticalAlignment: TextInput.AlignVCenter; clip: true
                                text: app.replText; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; selectionColor: MacStyle.accent
                                onTextChanged: app.replText = text
                                onAccepted: app.replaceOne()
                                Text { visible: !replIn.text; text: "Replace"; color: MacStyle.dim; font: replIn.font } }
                        }
                        MacPush { text: "Replace"; width: 72; height: 26; onClicked: app.replaceOne() }
                        MacPush { text: "Replace All"; width: 92; height: 26; onClicked: app.replaceAll() }
                    }
                }
                MacIconButton { anchors { right: parent.right; rightMargin: 10; top: parent.top; topMargin: 6 } width: 26; height: 26; symbol: "xmark"; iconSize: 11; onClicked: { app.findOpen = false; te.forceActiveFocus(); } }
            }

            // ============================================================ text area
            Flickable {
                id: flick
                x: 0; y: (findBar.visible ? findBar.y + findBar.height : (ruler.visible ? ruler.y + ruler.height : fbar.y + fbar.height))
                width: parent.width; height: parent.height - y
                clip: true; boundsBehavior: Flickable.StopAtBounds
                contentWidth: width; contentHeight: Math.max(height, te.contentHeight + 24)
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
                function ensureVisible(r) {
                    if (contentY >= r.y) contentY = r.y;
                    else if (contentY + height <= r.y + r.height) contentY = r.y + r.height - height + 6;
                }
                TextEdit {
                    id: te
                    x: 6; y: 6; width: flick.width - 12 - 14
                    wrapMode: TextEdit.Wrap; selectByMouse: true; persistentSelection: true; focus: true
                    textFormat: TextEdit.RichText
                    color: MacStyle.text; selectionColor: MacStyle.dark ? "#3f638b" : "#b4d7ff"; selectedTextColor: MacStyle.dark ? "#ffffff" : "#000000"
                    font.family: "Helvetica"; font.pointSize: 12
                    tabStopDistance: 36
                    onCursorRectangleChanged: flick.ensureVisible(cursorRectangle)
                    onTextChanged: { if (!app.loading) app.dirty = true; }
                    Component.onCompleted: forceActiveFocus()
                    MouseArea { anchors.fill: parent; acceptedButtons: Qt.NoButton; cursorShape: Qt.IBeamCursor }
                }
                MouseArea { anchors.fill: parent; z: -1; onPressed: { te.forceActiveFocus(); te.cursorPosition = te.length; } }
            }

            // ============================================================ pop-up lists of the format bar
            MouseArea { anchors.fill: parent; z: 190; visible: app.popup !== ""; onPressed: app.popup = "" }
            Rectangle {   // font family (long list: its own scrolling surface in the menu style)
                visible: app.popup === "font"; x: Math.max(6, Math.min(winRoot.width - width - 6, app.popupX)); y: fbar.y + 36; width: 230; height: 320; z: 200; radius: 12
                color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
                MacShadow { radius: 12; spread: 16; offsetY: 6; strength: 0.34 }
                MouseArea { anchors.fill: parent }
                ListView {
                    x: 5; y: 6; width: parent.width - 10; height: parent.height - 12; clip: true
                    model: Qt.fontFamilies()
                    delegate: MacMenuItem { required property string modelData; width: ListView.view.width; text: modelData; checked: fmt.fontFamily === modelData; onTriggered: { fmt.setFontFamily(modelData); app.popup = ""; te.forceActiveFocus(); } }
                }
            }
            MacMenuPanel {
                visible: app.popup === "face"; x: app.popupX; y: fbar.y + 36; width: 150; z: 200
                MacMenuItem { text: "Regular"; checked: !fmt.bold && !fmt.italic; onTriggered: { fmt.setBold(false); fmt.setItalic(false); app.popup = ""; te.forceActiveFocus(); } }
                MacMenuItem { text: "Italic"; checked: !fmt.bold && fmt.italic; onTriggered: { fmt.setBold(false); fmt.setItalic(true); app.popup = ""; te.forceActiveFocus(); } }
                MacMenuItem { text: "Bold"; checked: fmt.bold && !fmt.italic; onTriggered: { fmt.setBold(true); fmt.setItalic(false); app.popup = ""; te.forceActiveFocus(); } }
                MacMenuItem { text: "Bold Italic"; checked: fmt.bold && fmt.italic; onTriggered: { fmt.setBold(true); fmt.setItalic(true); app.popup = ""; te.forceActiveFocus(); } }
            }
            MacMenuPanel {
                visible: app.popup === "size"; x: app.popupX; y: fbar.y + 36; width: 90; z: 200
                Repeater { model: [9, 10, 11, 12, 13, 14, 18, 24, 36, 48, 64, 72]
                    delegate: MacMenuItem { required property int modelData; text: String(modelData); checked: Math.round(fmt.fontSize) === modelData; onTriggered: { fmt.setFontSize(modelData); app.popup = ""; te.forceActiveFocus(); } } }
            }
            MacMenuPanel {   // colour palette
                visible: app.popup === "color"; x: app.popupX; y: fbar.y + 36; width: 206; height: 168; z: 200
                Grid {
                    x: 10; y: 12; columns: 8; spacing: 4
                    Repeater {
                        model: ["#000000", "#434343", "#666666", "#999999", "#b7b7b7", "#d9d9d9", "#efefef", "#ffffff", "#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#00c7be", "#007aff", "#5856d6", "#af52de",
                                "#ff6961", "#ffb340", "#ffe066", "#6ee08a", "#66e0d9", "#66b0ff", "#9d9bf0", "#d28bf0", "#8e0f0a", "#a35a00", "#8a6d00", "#1b7a37", "#00756f", "#0044a3", "#2f2d85", "#6d2a8e"]
                        delegate: Rectangle { required property string modelData; width: 20; height: 20; radius: 4; color: modelData; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.2)
                            MouseArea { anchors.fill: parent; onClicked: { fmt.setColor(modelData); app.popup = ""; te.forceActiveFocus(); } } }
                    }
                }
            }
            MacMenuPanel {
                visible: app.popup === "list"; x: app.popupX; y: fbar.y + 36; width: 190; z: 200
                MacMenuItem { text: "None"; checked: fmt.listStyle === 0; onTriggered: { fmt.setListStyle(0); app.popup = ""; te.forceActiveFocus(); } }
                MacMenuItem { text: "Bulleted List"; checked: fmt.listStyle === 1; symbol: ""; onTriggered: { fmt.setListStyle(1); app.popup = ""; te.forceActiveFocus(); } }
                MacMenuItem { text: "Numbered List"; checked: fmt.listStyle === 2; onTriggered: { fmt.setListStyle(2); app.popup = ""; te.forceActiveFocus(); } }
            }
            MacMenuPanel {
                visible: app.popup === "spacing"; x: app.popupX; y: fbar.y + 36; width: 100; z: 200
                Repeater { model: [1.0, 1.15, 1.2, 1.5, 2.0, 2.5, 3.0]
                    delegate: MacMenuItem { required property real modelData; text: modelData.toFixed(modelData === 1.15 ? 2 : 1); checked: Math.abs(fmt.lineHeight - modelData) < 0.01; onTriggered: { fmt.setLineHeight(modelData); app.popup = ""; te.forceActiveFocus(); } } }
            }

            // ============================================================ properties (word count)
            Rectangle {
                visible: app.propsOpen; z: 210; anchors.centerIn: parent; width: 280; height: pc.height + 40; radius: 20
                color: MacStyle.panel; border.width: 1; border.color: MacStyle.panelEdge
                MacShadow { radius: 20; spread: 18; offsetY: 8; strength: 0.35 }
                MouseArea { anchors.fill: parent }
                Column {
                    id: pc; x: 20; y: 20; width: parent.width - 40; spacing: 8
                    Text { text: "Properties"; color: MacStyle.text; font.family: app.font; font.pixelSize: 14; font.weight: Font.DemiBold }
                    Repeater {
                        model: [{ k: "Words", v: fmt.wordCount() }, { k: "Characters", v: te.length }, { k: "Paragraphs", v: fmt.paragraphCount() }, { k: "Type", v: app.rich ? "Rich Text" : "Plain Text" }]
                        delegate: Row { required property var modelData; width: pc.width; spacing: 8
                            Text { width: pc.width * 0.5; text: modelData.k; color: MacStyle.dim; font.family: app.font; font.pixelSize: 13 }
                            Text { text: modelData.v; color: MacStyle.text; font.family: app.font; font.pixelSize: 13 } }
                    }
                    MacPush { anchors.right: parent.right; text: "Done"; primary: true; width: 70; onClicked: app.propsOpen = false }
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
            Rectangle {
                visible: dropIn.containsDrag; anchors.fill: parent; anchors.margins: 6; z: 301; radius: 12; color: Qt.rgba(0.04, 0.52, 1, 0.08)
                border.width: 3; border.color: MacStyle.accent
            }
            // ============================================================ open panel
            Item {
                visible: app.openPanel; anchors.fill: parent; z: 380
                Rectangle { anchors.fill: parent; color: MacStyle.scrim; MouseArea { anchors.fill: parent } }
                Rectangle {
                    anchors.centerIn: parent; width: 460; height: 420; radius: 26
                    color: MacStyle.dark ? "#2b2b2d" : "#f6f6f6"; border.width: 1; border.color: MacStyle.panelEdge
                    MacShadow { radius: 26; spread: 24; offsetY: 12; strength: 0.4 }
                    Text { x: 24; y: 18; text: "Open"; color: MacStyle.text; font.family: app.font; font.pixelSize: 13; font.weight: Font.Bold }
                    Rectangle {
                        x: 24; y: 44; width: parent.width - 48; height: 26; radius: 8; color: MacStyle.field
                        TextInput { anchors { fill: parent; leftMargin: 8; rightMargin: 8 } verticalAlignment: TextInput.AlignVCenter; clip: true; text: app.openDir; color: MacStyle.text; font.family: app.font; font.pixelSize: 12
                            selectionColor: MacStyle.accent; onAccepted: app.listDir(text.replace(/^~/, app.home)) }
                    }
                    ListView {
                        x: 24; y: 80; width: parent.width - 48; height: parent.height - 80 - 60; clip: true
                        model: [{ name: "..", path: app.openDir.substring(0, app.openDir.lastIndexOf("/")) || "/", kind: "dir" }].concat(app.openEntries)
                        delegate: Rectangle {
                            required property var modelData; required property int index
                            width: ListView.view.width; height: 26; radius: 6; color: ma.containsMouse ? MacStyle.capsuleHover : "transparent"
                            MacIcon { x: 8; anchors.verticalCenter: parent.verticalCenter; symbol: modelData.kind === "dir" ? "folder.fill" : "document"; size: 14; color: modelData.kind === "dir" ? MacStyle.accent : MacStyle.dim }
                            Text { x: 32; width: parent.width - 40; elide: Text.ElideRight; anchors.verticalCenter: parent.verticalCenter; text: modelData.label || modelData.name; color: MacStyle.text; font.family: app.font; font.pixelSize: 13 }
                            MouseArea { id: ma; anchors.fill: parent; hoverEnabled: true; onClicked: { if (modelData.kind === "dir") app.listDir(modelData.path); else { app.openPanel = false; app.openFile(modelData.path); } } }
                        }
                    }
                    MacPush { anchors { right: parent.right; rightMargin: 24; bottom: parent.bottom; bottomMargin: 20 } text: "Cancel"; onClicked: app.openPanel = false }
                }
            }

            // ============================================================ sheets
            MacSavePanel {
                id: sheet
                showKeep: false
                onAccepted: (path, format) => app.writeTo(path, format)
            }
            MacDialog {
                open: app.dialog.kind === "alert"; icon: "info.circle"; title: app.dialog.title || ""; message: app.dialog.message || ""
                MacPush { text: "OK"; primary: true; onClicked: app.dialog = ({ kind: "" }) }
            }
            MacDialog {
                open: app.dialog.kind === "unsaved"
                title: "Do you want to save the changes made to the document “" + app.docName + "”?"
                message: "Your changes will be lost if you don’t save them."
                MacPush { text: "Save…"; primary: true; onClicked: app.choose("save") }
                MacPush { text: "Cancel"; onClicked: app.choose("cancel") }
                MacPush { text: "Delete"; onClicked: app.choose("discard") }
            }
            MacDialog {
                open: app.dialog.kind === "confirmPlain"
                title: "Convert this document to plain text?"
                message: "Making a rich text document plain will lose all text styles (such as fonts and colors), images, and attachments."
                MacPush { text: "OK"; primary: true; onClicked: { app.dialog = ({ kind: "" }); app.doPlain(); } }
                MacPush { text: "Cancel"; onClicked: app.dialog = ({ kind: "" }) }
            }
        }
    }
}
