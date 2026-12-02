import Quickshell
import QtQuick
import QtQuick.Shapes
import "../mac"
import "../../"

// File icon, in the style of macOS Finder: pictures, PDFs and videos show their own thumbnail (a PDF its first page, a video a frame)
// with a thin edge; folders use the shell's folder art, and the special ones (Desktop, Documents, Downloads, Movies, Music, Pictures,
// Public) carry their glyph; every other file is a paper sheet with a folded corner whose drawing depends on the type: PDF, RTF, plain
// text, Markdown, spreadsheet, archive (zipper), audio, video, code, word processor and slides each look different.
Item {
    id: f
    property var item: null
    property real size: 64
    width: size; height: size
    readonly property string kind: item ? item.kind : "file"
    readonly property string ext3: {
        if (!item) return "";
        const n = item.name || item.label || "", i = n.lastIndexOf(".");
        return i > 0 ? n.substring(i + 1).toLowerCase() : "";
    }
    readonly property string ext: ext3.toUpperCase().slice(0, 4)
    readonly property string type: {
        const e = ext3;
        if (e === "pdf") return "pdf";
        if (e === "rtf" || e === "rtfd") return "rtf";
        if (e === "txt" || e === "log" || e === "text" || e === "nfo") return "txt";
        if (e === "md" || e === "markdown") return "md";
        if (["csv", "tsv", "xls", "xlsx", "ods", "numbers"].indexOf(e) >= 0) return "sheet";
        if (["zip", "tar", "gz", "tgz", "bz2", "tbz2", "xz", "txz", "7z", "rar", "zst", "iso"].indexOf(e) >= 0) return "archive";
        if (["mp3", "flac", "wav", "ogg", "oga", "m4a", "aac", "opus", "aiff", "wma"].indexOf(e) >= 0) return "audio";
        if (["mp4", "m4v", "mov", "mkv", "webm", "avi", "wmv", "flv"].indexOf(e) >= 0) return "video";
        if (["py", "js", "ts", "jsx", "tsx", "sh", "bash", "c", "h", "cpp", "hpp", "cc", "rs", "go", "java", "qml", "css", "scss", "lua", "json",
             "yaml", "yml", "toml", "xml", "html", "htm", "php", "rb", "sql", "ini", "conf", "cfg", "desktop", "service"].indexOf(e) >= 0) return "code";
        if (["doc", "docx", "odt", "pages"].indexOf(e) >= 0) return "doc";
        if (["ppt", "pptx", "odp", "key"].indexOf(e) >= 0) return "slides";
        return "other";
    }
    readonly property bool hasThumb: kind === "file" && !!(item && item.thumb)
    readonly property color accent: ({ pdf: "#e8453c", rtf: "#4a90e2", txt: "#8e8e93", md: "#8e5bd9", sheet: "#2fb25a", archive: "#b9893a", audio: "#fa3d63",
                                       video: "#7a5af8", code: "#1f9db8", doc: "#2f6fdc", slides: "#f08a24", other: "#8e8e93" })[type]

    // ---- folders
    Image {
        id: folderArt
        visible: f.kind === "dir"
        anchors.fill: parent
        source: Qt.resolvedUrl("../../assets/desktop/folder.svg"); sourceSize: Qt.size(f.size * 2, f.size * 2)
        fillMode: Image.PreserveAspectFit; smooth: true
        opacity: f.item && f.item.hidden ? 0.5 : 1
    }
    MacIcon {   // the glyph on Desktop, Documents, Downloads, Movies, Music, Pictures, Public
        readonly property var glyphs: ({ desktop: "menubar.dock.rectangle", documents: "document", downloads: "arrow.down.circle", movies: "film",
                                         music: "music.note", pictures: "photo", "public": "folder.badge.person.crop" })
        visible: f.kind === "dir" && !!f.item && !!f.item.special && f.size >= 24
        x: (f.width - width) / 2; y: f.height * 0.40
        symbol: f.item && f.item.special ? (glyphs[f.item.special] || "") : ""
        size: f.size * 0.36
        color: Qt.rgba(0.10, 0.34, 0.56, 0.55)
    }

    // ---- picture thumbnail, and the thumbnail of a PDF (first page) or a video (a frame)
    Item {
        visible: f.kind === "image" || f.hasThumb
        anchors.centerIn: parent
        width: img.paintedWidth; height: img.paintedHeight
        opacity: f.item && f.item.hidden ? 0.5 : 1
        Rectangle { anchors.fill: parent; anchors.margins: -1; color: "transparent"; border.width: 1; border.color: Qt.rgba(0, 0, 0, 0.18); radius: 1 }
        Image { id: img; anchors.centerIn: parent; width: f.size; height: f.size
            source: f.kind === "image" && f.item ? "file://" + f.item.path : (f.hasThumb ? "file://" + f.item.thumb : "")
            sourceSize: Qt.size(f.size * 2, f.size * 2); fillMode: Image.PreserveAspectFit; asynchronous: true; smooth: true; mipmap: true }
        Rectangle {   // a small play mark on a video's frame
            visible: f.type === "video" && f.size >= 32
            anchors { left: parent.left; bottom: parent.bottom; margins: 3 }
            width: f.size * 0.26; height: width; radius: width / 2; color: Qt.rgba(0, 0, 0, 0.55)
            MacIcon { anchors.centerIn: parent; symbol: "play.fill"; size: parent.width * 0.5; color: "white" }
        }
    }
    // ---- app icon from the desktop entry
    Image {
        visible: f.kind === "app"
        anchors.fill: parent
        source: {
            if (f.kind !== "app" || !f.item) return "";
            const ic = f.item.icon || "";
            if (ic === "") return Quickshell.iconPath("application-x-executable", true);
            return ic.charAt(0) === "/" ? "file://" + ic : Quickshell.iconPath(ic, "application-x-executable");
        }
        sourceSize: Qt.size(f.size * 2, f.size * 2); fillMode: Image.PreserveAspectFit; asynchronous: true
    }

    // ---- document sheet (everything else)
    Item {
        id: sheet
        visible: f.kind === "file" && !f.hasThumb
        anchors.centerIn: parent
        width: f.size * 0.74; height: f.size * 0.94
        opacity: f.item && f.item.hidden ? 0.5 : 1
        readonly property real fold: width * 0.26
        readonly property bool big: f.size >= 32
        readonly property color ink: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.30) : Qt.rgba(0, 0, 0, 0.22)
        Shape {
            anchors.fill: parent; antialiasing: true; preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.2); strokeWidth: 1
                fillColor: MacStyle.dark ? "#3a3a3c" : "#ffffff"
                startX: 1; startY: 1
                PathLine { x: sheet.width - sheet.fold; y: 1 }
                PathLine { x: sheet.width - 1; y: sheet.fold }
                PathLine { x: sheet.width - 1; y: sheet.height - 1 }
                PathLine { x: 1; y: sheet.height - 1 }
                PathLine { x: 1; y: 1 }
            }
            ShapePath {
                strokeColor: MacStyle.dark ? Qt.rgba(1, 1, 1, 0.22) : Qt.rgba(0, 0, 0, 0.2); strokeWidth: 1
                fillColor: MacStyle.dark ? "#4a4a4d" : "#e6e6e8"
                startX: sheet.width - sheet.fold; startY: 1
                PathLine { x: sheet.width - sheet.fold; y: sheet.fold }
                PathLine { x: sheet.width - 1; y: sheet.fold }
                PathLine { x: sheet.width - sheet.fold; y: 1 }
            }
        }
        // lines of text: RTF, plain text, Markdown and word-processor documents
        Column {
            visible: sheet.big && (f.type === "rtf" || f.type === "txt" || f.type === "md" || f.type === "doc")
            x: sheet.width * 0.14; y: sheet.height * (f.type === "rtf" ? 0.14 : 0.30); spacing: Math.max(2, f.size * 0.045)
            Repeater {
                model: f.type === "rtf" ? [0.36, 0.0, 0.58, 0.64, 0.5] : [0.62, 0.48, 0.6, 0.34]
                delegate: Rectangle {
                    required property real modelData
                    visible: modelData > 0
                    width: sheet.width * modelData; height: Math.max(1.5, f.size * 0.03); radius: 1
                    color: f.type === "doc" ? Qt.rgba(0.18, 0.44, 0.86, 0.55) : f.type === "md" ? Qt.rgba(0.56, 0.36, 0.85, 0.5) : sheet.ink
                }
            }
        }
        // spreadsheet grid
        Grid {
            visible: sheet.big && f.type === "sheet"
            x: sheet.width * 0.14; y: sheet.height * 0.30; columns: 3; spacing: 1.5
            Repeater { model: 9; delegate: Rectangle { width: sheet.width * 0.24; height: sheet.height * 0.13; color: index < 3 ? Qt.rgba(0.18, 0.7, 0.35, 0.6) : Qt.rgba(0.18, 0.7, 0.35, 0.22) } }
        }
        // zipper of an archive
        Column {
            visible: f.type === "archive"
            x: (sheet.width - width) / 2; y: 2; spacing: 1.5
            Repeater { model: sheet.big ? 7 : 4; delegate: Rectangle { width: index % 2 ? sheet.width * 0.12 : sheet.width * 0.2; height: Math.max(2, f.size * 0.035); color: f.accent; opacity: 0.85
                                                                     x: index % 2 ? sheet.width * 0.04 : 0 } }
        }
        // slides: a little stage
        Rectangle { visible: sheet.big && f.type === "slides"; x: sheet.width * 0.16; y: sheet.height * 0.32; width: sheet.width * 0.68; height: sheet.height * 0.3; radius: 2; color: Qt.rgba(0.94, 0.54, 0.14, 0.7) }
        // glyphs: PDF mark, audio, video, code
        Text { visible: sheet.big && f.type === "code"; anchors.horizontalCenter: parent.horizontalCenter; y: sheet.height * 0.30
               text: "</>"; color: f.accent; font.family: "monospace"; font.pixelSize: f.size * 0.2; font.weight: Font.Bold }
        MacIcon { visible: sheet.big && f.type === "audio"; x: (sheet.width - width) / 2; y: sheet.height * 0.28; symbol: "music.note"; size: f.size * 0.3; color: f.accent }
        MacIcon { visible: sheet.big && f.type === "video"; x: (sheet.width - width) / 2; y: sheet.height * 0.28; symbol: "film"; size: f.size * 0.3; color: f.accent }
        // the type badge at the foot: a coloured pill with the extension (PDF is the loud one)
        Rectangle {
            visible: sheet.big && f.ext !== "" && f.type !== "archive" || (f.type === "pdf")
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: parent.height * 0.09 }
            width: Math.max(f.size * 0.4, badge.implicitWidth + f.size * 0.12); height: f.size * 0.2; radius: height * 0.3
            color: f.type === "other" ? "transparent" : f.accent
            Text { id: badge; anchors.centerIn: parent; text: f.ext !== "" ? f.ext : f.type.toUpperCase()
                   color: f.type === "other" ? (MacStyle.dark ? "#a0a0a6" : "#7a7a80") : "white"
                   font.family: Theme.fontFamily; font.pixelSize: Math.max(7, f.size * 0.13); font.weight: Font.Bold }
        }
        // at list size there is no room for drawings: a coloured foot says the type
        Rectangle { visible: !sheet.big && f.type !== "other"; anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 2 } height: Math.max(3, f.size * 0.2); radius: 1; color: f.accent }
    }
}
