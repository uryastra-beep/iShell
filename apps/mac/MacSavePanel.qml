import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Save / Export sheet (macOS Save As panel: Save As, Where, File Format, Cancel / Save). Used by Preview and TextEdit.
// Real filesystem checks: missing folder, read-only folder, existing file -> Replace? sheet. Nothing is written here: it
// only returns the chosen path / format through `accepted`.
Item {
    id: p
    property bool open: false
    property string heading: ""              // small caption over the sheet ("Export As" / "Save")
    property string docName: ""              // name without extension
    property string folder: Quickshell.env("HOME")
    property var formats: []                 // [{ id, label, ext }]
    property int formatIndex: 0
    property bool showKeep: false
    property string keepLabel: "Keep changes in original document"
    property bool keep: true
    property string error: ""
    property bool confirmReplace: false
    property string pendingPath: ""
    readonly property string home: Quickshell.env("HOME")
    // the system's own folder names (Escritorio, Documentos, Descargas...), in Finder's order
    property var places: [
        { name: MacDirs.nameOf(MacDirs.desktop), path: MacDirs.desktop }, { name: MacDirs.nameOf(MacDirs.documents), path: MacDirs.documents },
        { name: MacDirs.nameOf(MacDirs.downloads), path: MacDirs.downloads }, { name: MacDirs.nameOf(MacDirs.pictures), path: MacDirs.pictures },
        { name: MacDirs.nameOf(MacDirs.videos), path: MacDirs.videos }, { name: MacDirs.nameOf(MacDirs.music), path: MacDirs.music },
        { name: home.substring(home.lastIndexOf("/") + 1), path: home }
    ]
    property bool showPath: false
    property bool formatOpen: false
    property bool whereOpen: false
    signal accepted(string path, string format, bool keepOriginal)
    signal cancelled()
    anchors.fill: parent
    visible: open
    z: 400

    readonly property var fmt: formats.length ? formats[Math.min(formatIndex, formats.length - 1)] : ({ id: "", label: "", ext: "" })
    function whereName() {
        for (const pl of places) if (pl.path === folder) return pl.name;
        return folder.substring(folder.lastIndexOf("/") + 1) || "/";
    }
    function fullName() {
        let n = nameIn.text.trim();
        if (n === "") return "";
        const e = fmt.ext ? "." + fmt.ext : "";
        if (e && n.toLowerCase().endsWith(e.toLowerCase())) return n;
        return n + e;
    }
    onOpenChanged: if (open) { showPath = false; nameIn.text = docName; error = ""; confirmReplace = false; formatOpen = false; whereOpen = false; nameIn.forceActiveFocus(); nameIn.selectAll(); }

    function tryAccept(replaceOk) {
        const n = fullName();
        if (n === "") { error = "Enter a name."; return; }
        if (n.indexOf("/") >= 0) { error = "A name can’t contain “/”."; return; }
        checkProc.target = folder + "/" + n; checkProc.replaceOk = replaceOk === true;
        checkProc.command = ["sh", "-c", "d=\"$1\"; t=\"$2\"; if [ ! -d \"$d\" ]; then echo nofolder; elif [ ! -w \"$d\" ]; then echo readonly; elif [ -e \"$t\" ]; then echo exists; else echo ok; fi", "sh", folder, checkProc.target];
        checkProc.running = false; checkProc.running = true;
    }
    Process {
        id: checkProc
        property string target: ""
        property bool replaceOk: false
        stdout: StdioCollector {
            onStreamFinished: {
                const r = text.trim();
                if (r === "nofolder") p.error = "The folder “" + p.folder + "” does not exist.";
                else if (r === "readonly") p.error = "You don’t have permission to save in “" + p.whereName() + "”.";
                else if (r === "exists" && !checkProc.replaceOk) { p.pendingPath = checkProc.target; p.confirmReplace = true; }
                else { p.open = false; p.accepted(checkProc.target, p.fmt.id, p.keep); }
            }
        }
    }

    Rectangle { anchors.fill: parent; color: MacStyle.scrim; MouseArea { anchors.fill: parent; onClicked: { p.formatOpen = false; p.whereOpen = false; } } }
    Rectangle {
        id: sheet
        anchors.centerIn: parent
        width: 470; height: body.height + 52; radius: 26
        color: MacStyle.dark ? "#2b2b2d" : "#f6f6f6"; border.width: 1; border.color: MacStyle.panelEdge
        MacShadow { radius: 26; spread: 24; offsetY: 12; strength: 0.4 }
        Column {
            id: body
            x: 26; y: 26; width: parent.width - 52; spacing: 14
            Row {   // Save As
                spacing: 12; height: 28
                Text { width: 100; height: 28; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; text: "Save As:"; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13 }
                Rectangle {
                    width: body.width - 112; height: 28; radius: 8
                    color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.08) : "#ffffff"
                    border.width: nameIn.activeFocus ? 3 : 1; border.color: nameIn.activeFocus ? Qt.rgba(0, 0.48, 1, 0.55) : MacStyle.capsuleEdge
                    TextInput {
                        id: nameIn
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        verticalAlignment: TextInput.AlignVCenter
                        color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13; clip: true
                        selectionColor: MacStyle.accent; selectedTextColor: "white"
                        onTextChanged: p.error = ""
                        onAccepted: p.tryAccept(false)
                        Keys.onEscapePressed: { p.open = false; p.cancelled(); }
                    }
                }
            }
            Row {   // Tags: shown like the Mac sheet, inert on Linux (no Finder tags)
                spacing: 12; height: 28
                Text { width: 100; height: 28; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; text: "Tags:"; color: MacStyle.dim; font.family: MacStyle.font; font.pixelSize: 13 }
                Rectangle { width: body.width - 112; height: 28; radius: 8; color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.04) : "#fbfbfb"; border.width: 1; border.color: MacStyle.capsuleEdge; opacity: 0.7 }
            }
            Row {   // File Format
                visible: p.formats.length > 1
                spacing: 12; height: 28
                Text { width: 100; height: 28; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; text: "File Format:"; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13 }
                Rectangle {
                    width: body.width - 112; height: 28; radius: 14
                    color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.12) : "#ffffff"; border.width: 1; border.color: MacStyle.capsuleEdge
                    Text { x: 12; anchors.verticalCenter: parent.verticalCenter; text: p.fmt.label; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13 }
                    MacIcon { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } symbol: "chevron.up.chevron.down"; size: 10; color: MacStyle.dim }
                    MouseArea { anchors.fill: parent; onClicked: { p.formatOpen = !p.formatOpen; p.whereOpen = false; } }
                }
            }
            Row {   // Where
                spacing: 12; height: 28
                Text { width: 100; height: 28; verticalAlignment: Text.AlignVCenter; horizontalAlignment: Text.AlignRight; text: "Where:"; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13 }
                Rectangle {
                    width: body.width - 112; height: 28; radius: 14
                    color: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.12) : "#ffffff"; border.width: 1; border.color: MacStyle.capsuleEdge
                    MacIcon { x: 10; anchors.verticalCenter: parent.verticalCenter; symbol: "folder.fill"; size: 14; color: MacStyle.accent }
                    Text { x: 32; width: parent.width - 60; elide: Text.ElideMiddle; anchors.verticalCenter: parent.verticalCenter; text: p.whereName(); color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13 }
                    MacIcon { anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter } symbol: "chevron.up.chevron.down"; size: 10; color: MacStyle.dim }
                    MouseArea { anchors.fill: parent; onClicked: { p.whereOpen = !p.whereOpen; p.formatOpen = false; } }
                }
            }
            Row {   // folder path (editable): only shown after choosing "Other…" in Where
                visible: p.showPath
                spacing: 12; height: 26
                Item { width: 100; height: 1 }
                Rectangle {
                    width: body.width - 112; height: 26; radius: 8; color: MacStyle.field
                    TextInput {
                        id: pathIn
                        anchors { fill: parent; leftMargin: 8; rightMargin: 8 }
                        verticalAlignment: TextInput.AlignVCenter; clip: true
                        text: p.folder; color: MacStyle.dim; font.family: MacStyle.font; font.pixelSize: 12
                        selectionColor: MacStyle.accent
                        onEditingFinished: { let v = text.trim(); if (v.indexOf("~") === 0) v = p.home + v.substring(1); if (v !== "") p.folder = v; }
                    }
                }
            }
            Row {
                visible: p.showKeep
                spacing: 8; leftPadding: 112; height: 22
                Rectangle {
                    width: 18; height: 18; radius: 5; anchors.verticalCenter: parent.verticalCenter
                    color: p.keep ? MacStyle.accent : (MacStyle.dark ? Qt.rgba(1, 1, 1, 0.1) : "#ffffff"); border.width: p.keep ? 0 : 1; border.color: MacStyle.capsuleEdge
                    MacIcon { visible: p.keep; anchors.centerIn: parent; symbol: "checkmark"; size: 11; color: "white" }
                    MouseArea { anchors.fill: parent; onClicked: p.keep = !p.keep }
                }
                Text { anchors.verticalCenter: parent.verticalCenter; text: p.keepLabel; color: MacStyle.text; font.family: MacStyle.font; font.pixelSize: 13 }
            }
            Text { visible: p.error !== ""; width: parent.width; wrapMode: Text.Wrap; horizontalAlignment: Text.AlignHCenter; text: p.error; color: MacStyle.danger; font.family: MacStyle.font; font.pixelSize: 12 }
            Item {
                width: parent.width; height: 30
                Row {
                    anchors.right: parent.right; spacing: 10
                    MacPush { text: "Cancel"; onClicked: { p.open = false; p.cancelled(); } }
                    MacPush { text: "Save"; primary: true; onClicked: p.tryAccept(false) }
                }
            }
        }
        // File Format list (opens over the sheet like the real popup)
        MacMenuPanel {
            visible: p.formatOpen
            x: 138; y: 146; width: sheet.width - 164
            Repeater {
                model: p.formats
                delegate: MacMenuItem { required property var modelData; required property int index; text: modelData.label; checked: p.formatIndex === index
                    onTriggered: { p.formatIndex = index; p.formatOpen = false; } }
            }
        }
        MacMenuPanel {
            visible: p.whereOpen
            x: 138; y: 188; width: 220
            Repeater {
                model: p.places
                delegate: MacMenuItem { required property var modelData; text: modelData.name; symbol: "folder.fill"; checked: p.folder === modelData.path
                    onTriggered: { p.folder = modelData.path; pathIn.text = modelData.path; p.whereOpen = false; } }
            }
            MacMenuItem { separator: true }
            MacMenuItem { text: "Other…"; onTriggered: { p.showPath = true; p.whereOpen = false; pathIn.forceActiveFocus(); } }
        }
    }
    MacDialog {   // existing file
        open: p.confirmReplace
        title: "“" + p.fullName() + "” already exists. Do you want to replace it?"
        message: "A file with the same name already exists in “" + p.whereName() + "”. Replacing it will overwrite its current contents."
        MacPush { text: "Replace"; primary: true; destructive: true; onClicked: { p.confirmReplace = false; p.tryAccept(true); } }
        MacPush { text: "Cancel"; onClicked: p.confirmReplace = false }
    }
}
