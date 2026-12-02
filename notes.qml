//@ pragma UseQApplication
//@ pragma AppId com.ishell.notes
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtQuick.Controls.impl as Impl
import Quickshell
import Quickshell.Io
import "apps/notes"

ShellRoot {
    id: app
    property var notes: []
    property var folders: []
    property string folder: "all"
    property string selected: ""
    property string query: ""
    property bool searchOpen: false
    property string sortBy: "modified"
    property bool descending: true
    property bool grouped: true
    property bool sidebar: true
    property bool gallery: false
    property bool galleryEditing: false
    property bool compactEditing: false
    property bool loading: true
    property bool loadingEditor: false
    property bool dirty: false
    property bool closing: false
    property string error: ""
    property string savedText: ""
    property string linkKind: ""
    property string editingFolder: ""
    property var pendingSaves: ({})
    property var drafts: ({})
    property int saveSerial: 0
    readonly property bool compact: window.width < 820
    readonly property var current: notes.find(n => n.id === selected) || null
    readonly property string folderName: folder === "all" ? "Todas las notas" : folder === "trash" ? "Eliminadas" : (folders.find(f=>f.id===folder) || {name:"Notas"}).name
    readonly property var shown: notes.filter(n => (folder === "trash" ? n.deleted : !n.deleted && (folder === "all" || n.folder === folder)) && (!query || (n.title+"\n"+n.plain).toLocaleLowerCase().includes(query.toLocaleLowerCase()))).sort((a,b) => {
        if(a.pinned!==b.pinned)return b.pinned-a.pinned;
        const v = sortBy === "title" ? (a.title||"Nueva nota").localeCompare(b.title||"Nueva nota") : a[sortBy]-b[sortBy];
        return sortBy === "title" ? (descending ? v : -v) : (descending ? -v : v);
    })
    function send(req) { if (store.running) store.write(JSON.stringify(req)+"\n"); }
    function action(req) { flush(); send(req); }
    function flush() {
        autosave.stop();
        if (!dirty || !current)return;
        const req={op:"edit",id:selected,seq:++saveSerial,html:editor.text,plain:app.plainText()};
        pendingSaves[String(req.seq)]=req;drafts[selected]=req;send(req);dirty=false;savedText="Guardando…";
    }
    function updateLocal() {
        if (loadingEditor || !current)return;
        dirty=true;savedText="";
        const plain=app.plainText(), html=editor.text;
        notes=notes.map(n=>n.id===selected ? Object.assign({},n,{html:html,plain:plain,title:plain.split("\n").find(t=>t.trim())||"",modified:Date.now()/1000}) : n);
        autosave.restart();
    }
    function pick(id) {
        flush();selected=id;loadingEditor=true;
        editor.text=current ? current.html : "";editor.cursorPosition=0;
        loadingEditor=false;dirty=false;
        compactEditing=true;galleryEditing=true;
    }
    function chooseFolder(id) {
        flush();folder=id;query="";search.text="";compactEditing=false;galleryEditing=false;
        pick(shown.length ? shown[0].id : "");compactEditing=false;galleryEditing=false;
    }
    function newNote() { query="";search.text="";action({op:"new",folder:folder}); }
    function receive(r) {
        if (!r.ok) { if(closing){closing=false;window.visible=true;} error=r.error||"No se pudo guardar. Tus cambios siguen en el editor.";loading=false;return; }
        error="";
        if (r.op === "edit") {delete pendingSaves[String(r.seq)];if(drafts[r.id]&&drafts[r.id].seq===r.seq)delete drafts[r.id];if(!dirty)savedText="Guardado";if(closing&&Object.keys(pendingSaves).length===0)Qt.quit();return;}
        if(r.op === "export") {savedText="Exportado";return;}
        if (r.op === "attach") {
            if(r.id!==selected)return;
            const label=escapeHtml(r.name);
            insert(r.image ? '<p><img src="'+r.url+'" width="440"/></p><p></p>' : '<p><a href="'+r.url+'">📎 '+label+'</a></p><p></p>');return;
        }
        if(r.op === "drawing") {drawing.saveTo(r.path,r.url);return;}
        if(r.notes) {
            const draft=current && dirty ? {id:selected,html:editor.text,plain:app.plainText()} : null;
            notes=r.notes.map(n=>{
                const d=drafts[n.id];return d?Object.assign({},n,{html:d.html,plain:d.plain,title:d.plain.split("\n").find(t=>t.trim())||""}):n;
            });folders=r.folders;loading=false;
            if (draft) notes=notes.map(n=>n.id===draft.id ? Object.assign({},n,draft) : n);
            if(r.folder)folder=r.folder;
            if(siriNote && notes.some(n=>n.id===siriNote)) {const ident=siriNote;siriNote="";folder="all";query="";search.text="";pick(ident);}
            else if(r.selected) {if(folder==="trash")folder="all";pick(r.selected);editor.cursorSelection.font.pixelSize=24;editor.cursorSelection.font.bold=true;editor.forceActiveFocus();}
            else if(!shown.some(n=>n.id===selected)) {pick(shown.length?shown[0].id:"");compactEditing=false;galleryEditing=false;}
        }
    }
    function plainText() {return editor.getText(0,editor.length).replace(/[\u2028\u2029]/g,"\n");}
    function escapeHtml(t) { return String(t).replace(/&/g,"&amp;").replace(/</g,"&lt;").replace(/>/g,"&gt;").replace(/"/g,"&quot;"); }
    function insert(html) { if (!current || current.deleted)return;editor.insert(editor.cursorPosition,html);editor.forceActiveFocus(); }
    function format(kind) {
        if(!current || current.deleted)return;
        const s=editor.cursorSelection;
        if(kind==="bold")s.font.bold=!s.font.bold;
        else if(kind==="italic")s.font.italic=!s.font.italic;
        else if(kind==="underline")s.font.underline=!s.font.underline;
        else if(kind==="strike")s.font.strikeout=!s.font.strikeout;
        else {s.font.pixelSize=kind==="title"?26:kind==="heading"?20:kind==="subheading"?17:15;s.font.bold=kind!=="body";}
        editor.forceActiveFocus();
    }
    function list(type) {
        const text=editor.selectedText;
        const lines=(text||" ").split(/[\n\u2028\u2029]/).map(t=>escapeHtml(t));
        const start=editor.selectionStart,end=editor.selectionEnd;
        let markup;
        if(type==="check")markup=lines.map(t=>'<p><a style="text-decoration:none;color:'+NotesStyle.accent+'" href="check:0">☐</a> '+t+'</p>').join("");
        else markup='<'+type+'>'+lines.map(t=>'<li>'+t+'</li>').join("")+'</'+type+'><p></p>';
        editor.remove(start,end);editor.insert(start,markup);editor.forceActiveFocus();
    }
    function toggleCheckAt(x,y) {
        const p=editor.positionAt(x,y);
        // positionAt identifies the clicked checkbox without rewriting the document.
        let start=Math.max(0,p-1),end=Math.min(editor.length,p+2);
        for(let i=start;i<end;i++) {
            const c=editor.getText(i,i+1);
            if(c==="☐" || c==="☑") {const a=editor.positionToRectangle(i),b=editor.positionToRectangle(i+1);if(x<a.x-2||x>b.x+2||y<a.y||y>a.y+a.height)return;editor.remove(i,i+1);editor.insert(i,'<a style="text-decoration:none;color:'+NotesStyle.accent+'" href="check:0">'+(c==="☐"?"☑":"☐")+'</a>');return;}
        }
    }
    function groupName(n) {
        if(n.pinned)return "Fijadas";
        if(!grouped || sortBy==="title")return "";
        const date=new Date(n[sortBy]*1000),now=new Date(),days=Math.floor((now-date)/86400000);
        if(date.toDateString()===now.toDateString())return "Hoy";
        if(days<7)return "Últimos 7 días";
        if(days<30)return "Últimos 30 días";
        return Qt.formatDate(date,"MMMM yyyy");
    }
    property string siriNote: Quickshell.env("ISHELL_NOTES_SELECT") || ""
    IpcHandler {
        target:"notes"
        function show():void {window.visible=true;scene.forceActiveFocus();}
        function refresh():void {app.flush();app.send({op:"list"});}
        function openNote(id:string):void {app.flush();app.siriNote=id;app.send({op:"list"});window.visible=true;scene.forceActiveFocus();}
    }
    Timer { id: autosave; interval: 450; onTriggered: app.flush() }
    Process {
        id: store
        command: ["python3",Quickshell.shellPath("scripts/notes-store.py")]
        stdinEnabled: true
        running: true
        onStarted: app.send({op:"list"})
        stdout: SplitParser { onRead: data => { try { app.receive(JSON.parse(data)); } catch(e) { app.error="No se pudo leer la biblioteca de notas."; } } }
        onExited: (code,status) => {app.loading=false;app.error="El guardado se detuvo. Mantén esta ventana abierta para conservar los cambios.";}
    }
    FloatingWindow {
        id: window
        title: "Notas"
        implicitWidth: 1180; implicitHeight: 760
        minimumSize: Qt.size(540,420)
        color: NotesStyle.canvas
        visible: true
        onClosed: {app.closing=true;app.flush();if(Object.keys(app.pendingSaves).length===0)Qt.quit();}
        Control {
            id: scene; anchors.fill: parent
            palette.window: NotesStyle.canvas;palette.base: NotesStyle.canvas;palette.text: NotesStyle.text;palette.windowText: NotesStyle.text
            palette.buttonText: NotesStyle.text;palette.button: NotesStyle.capsule;palette.highlight: NotesStyle.selection;palette.highlightedText: NotesStyle.text
            Shortcut { sequence: "Ctrl+N"; onActivated: app.newNote() }
            Shortcut { sequence: "Ctrl+S"; onActivated: app.flush() }
            Shortcut { sequence: "Ctrl+F"; onActivated: {app.searchOpen=true;search.forceActiveFocus();} }
            Shortcut { sequence: "Ctrl+B"; enabled: !!app.current; onActivated: app.format("bold") }
            Shortcut { sequence: "Ctrl+I"; enabled: !!app.current; onActivated: app.format("italic") }
            Shortcut { sequence: "Ctrl+U"; enabled: !!app.current; onActivated: app.format("underline") }
            Shortcut { sequence: "Ctrl+Shift+7"; enabled: !!app.current; onActivated: app.list("ol") }
            RowLayout {
                anchors.fill: parent;spacing:0
                Rectangle {
                    id: sidebarPanel
                    visible: app.sidebar && !app.compact && window.width >= 1000
                    Layout.preferredWidth: 220;Layout.fillHeight: true
                    color: NotesStyle.sidebar
                    ColumnLayout {
                        anchors.fill: parent;anchors.margins:12;spacing:5
                        RowLayout {
                            Layout.fillWidth:true;Layout.preferredHeight:48
                            NotesButton {symbol:"folder.badge.plus";text:"Nueva carpeta";onClicked:{app.editingFolder="";folderName.text="";folderDialog.open();}}
                            NotesButton {symbol:"sidebar.left";text:"Ocultar carpetas";onClicked:app.sidebar=false}
                            Item {Layout.fillWidth:true}
                            NotesButton {symbol:"ellipsis.circle";text:"Opciones de carpeta";onClicked:folderMenu.popup()}
                        }
                        Label {text:"En mi PC";color:NotesStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:11;font.weight:Font.DemiBold;leftPadding:9;Layout.bottomMargin:4}
                        Repeater {
                            model: [{id:"all",name:"Todas las notas"}].concat(app.folders).concat([{id:"trash",name:"Eliminadas"}])
                            delegate: AbstractButton {
                                id: folderRow
                                required property var modelData
                                Layout.fillWidth:true;implicitHeight:33;hoverEnabled:true
                                Accessible.name:modelData.name
                                background:Rectangle {radius:8;color:app.folder===folderRow.modelData.id ? NotesStyle.selection : folderRow.hovered?NotesStyle.hover:"transparent";border.width:folderRow.activeFocus?1:0;border.color:NotesStyle.accent}
                                contentItem:RowLayout {
                                    spacing:9
                                    Impl.IconImage {Layout.leftMargin:9;Layout.preferredWidth:17;Layout.preferredHeight:17;source:Qt.resolvedUrl("assets/notes/"+(folderRow.modelData.id==="trash"?"trash":"folder")+".png");color:NotesStyle.accent;fillMode:Image.PreserveAspectFit}
                                    Label {text:folderRow.modelData.name;Layout.fillWidth:true;elide:Text.ElideRight;color:NotesStyle.text;font.family:Theme.fontFamily;font.pixelSize:13}
                                    Label {text:app.notes.filter(n=>folderRow.modelData.id==="trash"?n.deleted:!n.deleted&&(folderRow.modelData.id==="all"||n.folder===folderRow.modelData.id)).length;Layout.rightMargin:10;color:NotesStyle.secondary;font.pixelSize:12}
                                }
                                onClicked:app.chooseFolder(modelData.id)
                            }
                        }
                        Item {Layout.fillHeight:true}
                        RowLayout {
                            Layout.fillWidth:true
                            NotesButton {symbol:"folder.badge.plus";caption:"";text:"Nueva carpeta";onClicked:{app.editingFolder="";folderName.text="";folderDialog.open();}}
                            Label {text:"Nueva carpeta";color:NotesStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12;MouseArea{anchors.fill:parent;onClicked:{app.editingFolder="";folderName.text="";folderDialog.open();}}}
                            Item {Layout.fillWidth:true}
                            NotesButton {symbol:NotesStyle.dark?"moon":"sun.max";text:"Apariencia";onClicked:themeMenu.popup()}
                        }
                    }
                }
                Rectangle {visible:sidebarPanel.visible;Layout.preferredWidth:1;Layout.fillHeight:true;color:NotesStyle.line;opacity:0.5}
                Rectangle {
                    id: listPanel
                    visible: !app.compact || !app.compactEditing
                    Layout.preferredWidth:app.gallery&&!app.galleryEditing ? -1:270
                    Layout.fillWidth:app.compact || (app.gallery&&!app.galleryEditing)
                    Layout.fillHeight:true;color:NotesStyle.inset
                    ColumnLayout {
                        anchors.fill:parent;spacing:0
                        RowLayout {
                            Layout.fillWidth:true;Layout.preferredHeight:58;Layout.leftMargin:12;Layout.rightMargin:12;spacing:3
                            NotesButton {visible:!sidebarPanel.visible;symbol:"sidebar.left";text:"Carpetas";onClicked:app.compact?compactFolders.popup():app.sidebar=true}
                            ColumnLayout {
                                Layout.fillWidth:true;spacing:2;Layout.leftMargin:9
                                Label {text:app.folderName;Layout.fillWidth:true;elide:Text.ElideRight;color:NotesStyle.text;font.family:Theme.fontFamily;font.pixelSize:14;font.weight:Font.DemiBold}
                                Label {text:app.shown.length+(app.shown.length===1?" nota":" notas");color:NotesStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:11}
                            }
                            NotesButton {symbol:"ellipsis.circle";glass:true;text:"Vista y orden";onClicked:viewMenu.popup()}
                            NotesButton {visible:app.compact||app.gallery&&!app.galleryEditing;symbol:"square.and.pencil";glass:true;text:"Nueva nota";onClicked:app.newNote()}
                        }
                        Rectangle {
                            visible:app.searchOpen
                            Layout.fillWidth:true;Layout.preferredHeight:29;Layout.leftMargin:14;Layout.rightMargin:14;Layout.bottomMargin:12
                            radius:8;color:NotesStyle.hover
                            Impl.IconImage {x:8;anchors.verticalCenter:parent.verticalCenter;width:13;height:13;source:"assets/notes/magnifyingglass.png";color:NotesStyle.secondary}
                            TextField {id:search;anchors.fill:parent;leftPadding:28;rightPadding:8;text:app.query;onTextEdited:app.query=text;placeholderText:"Buscar";font.family:Theme.fontFamily;font.pixelSize:12;color:NotesStyle.text;placeholderTextColor:NotesStyle.secondary;selectByMouse:true;Keys.onEscapePressed:{app.query="";text="";app.searchOpen=false;editor.forceActiveFocus();}background:Item{}}
                        }
                        Flickable {
                            id: noteList;Layout.fillWidth:true;Layout.fillHeight:true;clip:true
                            contentWidth:width;contentHeight:listColumn.implicitHeight
                            ScrollBar.vertical:ScrollBar {policy:ScrollBar.AsNeeded}
                            Column {
                                id:listColumn;width:parent.width;spacing:0
                                Repeater {
                                    model:app.gallery&&!app.galleryEditing ? [] : app.shown
                                    delegate:Column {
                                        id:noteRow
                                        required property var modelData
                                        required property int index
                                        width:listColumn.width
                                        readonly property string group:app.groupName(modelData)
                                        Item {width:parent.width;height:noteRow.group && (noteRow.index===0||app.groupName(app.shown[noteRow.index-1])!==noteRow.group)?31:0;visible:height>0;Text{x:24;anchors.bottom:parent.bottom;anchors.bottomMargin:6;text:noteRow.group;color:NotesStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:11;font.weight:Font.DemiBold}}
                                        AbstractButton {
                                            id:noteButton;width:parent.width-20;x:10;implicitHeight:77;hoverEnabled:true
                                            leftPadding:14;rightPadding:14;topPadding:12;bottomPadding:10
                                            Accessible.name:noteRow.modelData.title||"Nueva nota"
                                            background:Rectangle {radius:9;color:app.selected===noteRow.modelData.id?NotesStyle.selection:noteButton.hovered?NotesStyle.hover:"transparent";border.width:noteButton.activeFocus?1:0;border.color:NotesStyle.accent}
                                            contentItem:Column {
                                                spacing:4
                                                Text {width:parent.width;text:noteRow.modelData.title||"Nueva nota";font.family:Theme.fontFamily;font.pixelSize:13;font.weight:Font.DemiBold;elide:Text.ElideRight;color:NotesStyle.text}
                                                Row {spacing:6;width:parent.width;Text {text:Qt.formatDateTime(new Date(noteRow.modelData.modified*1000),"d/M/yy");font.pixelSize:11;color:NotesStyle.secondary}Text {width:Math.max(0,parent.width-65);text:noteRow.modelData.plain.split("\n").slice(1).join(" ").trim()||"Sin texto adicional";font.family:Theme.fontFamily;font.pixelSize:11;color:NotesStyle.secondary;elide:Text.ElideRight}}
                                                Text {visible:app.folder==="all";text:"▱ "+(app.folders.find(f=>f.id===noteRow.modelData.folder)||{name:"Notas"}).name;font.pixelSize:10;color:NotesStyle.secondary}
                                            }
                                            onClicked:app.pick(noteRow.modelData.id)
                                            onPressAndHold:{app.pick(noteRow.modelData.id);noteMenu.popup();}
                                        }
                                        Rectangle {x:24;width:parent.width-48;height:1;color:NotesStyle.line;opacity:app.selected===noteRow.modelData.id?0:0.35}
                                    }
                                }
                                Flow {
                                    width:parent.width;spacing:14;padding:0
                                    visible:app.gallery&&!app.galleryEditing
                                    Repeater {
                                        model:app.gallery&&!app.galleryEditing?app.shown:[]
                                        delegate:AbstractButton {
                                            id:tile;required property var modelData
                                            width:Math.max(180,(noteList.width-42)/Math.max(1,Math.floor(noteList.width/220)));height:190;hoverEnabled:true
                                            Accessible.name:modelData.title||"Nueva nota"
                                            background:Rectangle{radius:12;color:NotesStyle.canvas;border.width:tile.hovered?2:1;border.color:tile.hovered?NotesStyle.accent:NotesStyle.line}
                                            contentItem:Column {padding:16;spacing:10;Text {width:tile.width-32;text:tile.modelData.title||"Nueva nota";color:NotesStyle.text;font.family:Theme.fontFamily;font.pixelSize:15;font.bold:true;elide:Text.ElideRight}Text{width:tile.width-32;height:100;text:tile.modelData.plain.split("\n").slice(1).join("\n");color:NotesStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12;wrapMode:Text.Wrap;clip:true}Text{text:Qt.formatDate(new Date(tile.modelData.modified*1000),"d MMM yyyy");color:NotesStyle.secondary;font.pixelSize:11}}
                                            onClicked:app.pick(modelData.id)
                                        }
                                    }
                                }
                            }
                            Label {anchors.centerIn:parent;visible:!app.loading&&app.shown.length===0;text:app.query?"Sin resultados":"Sin notas";color:NotesStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:16}
                        }
                        Label {Layout.fillWidth:true;Layout.preferredHeight:26;text:app.shown.length+(app.shown.length===1?" nota":" notas");horizontalAlignment:Text.AlignHCenter;color:NotesStyle.secondary;font.pixelSize:11}
                    }
                }
                Rectangle {visible:editorPanel.visible;Layout.preferredWidth:1;Layout.fillHeight:true;color:NotesStyle.line;opacity:0.6}
                Rectangle {
                    id:editorPanel;visible:(!app.compact || app.compactEditing)&&(!app.gallery||app.galleryEditing)
                    Layout.fillWidth:true;Layout.fillHeight:true;color:NotesStyle.canvas
                    ColumnLayout {
                        anchors.fill:parent;spacing:0
                        Rectangle {
                            Layout.fillWidth:true;Layout.preferredHeight:58;color:NotesStyle.toolbar
                            RowLayout {
                                anchors.fill:parent;anchors.leftMargin:14;anchors.rightMargin:14;spacing:5
                                NotesButton {visible:app.compact||app.gallery;symbol:"chevron.left";text:"Volver a notas";onClicked:{app.flush();app.compactEditing=false;app.galleryEditing=false;}}
                                NotesButton {symbol:"square.and.pencil";glass:true;text:"Nueva nota";onClicked:app.newNote()}
                                Item {Layout.fillWidth:true}
                                Rectangle {
                                    Layout.preferredWidth:formatControls.implicitWidth+8;Layout.preferredHeight:36;radius:18;color:NotesStyle.capsule
                                    RowLayout {id:formatControls;anchors.centerIn:parent;spacing:1
                                NotesButton {caption:"Aa";text:"Formato";enabled:!!app.current&&!app.current.deleted;onClicked:formatMenu.popup()}
                                NotesButton {symbol:"checklist";text:"Lista de tareas";enabled:!!app.current&&!app.current.deleted;onClicked:app.list("check")}
                                NotesButton {symbol:"tablecells";text:"Insertar tabla";enabled:!!app.current&&!app.current.deleted;onClicked:app.insert('<table border="1" cellspacing="0" cellpadding="8" width="95%"><tr><td width="50%"> </td><td> </td></tr><tr><td> </td><td> </td></tr></table><p></p>')}
                                NotesButton {symbol:"paperclip";text:"Adjuntar";enabled:!!app.current&&!app.current.deleted;onClicked:attachmentMenu.popup()}
                                NotesButton {visible:window.width>1000;symbol:"pencil.tip.crop.circle";text:"Dibujar";enabled:!!app.current&&!app.current.deleted;onClicked:drawing.open()}
                                    }
                                }
                                Item {Layout.fillWidth:true}
                                NotesButton {symbol:"square.and.arrow.up";glass:true;text:"Compartir nota";enabled:!!app.current;onClicked:shareMenu.popup()}
                                NotesButton {symbol:"ellipsis.circle";glass:true;text:"Más opciones";enabled:!!app.current;onClicked:noteMenu.popup()}
                                NotesButton {symbol:"magnifyingglass";glass:true;text:"Buscar notas";selected:app.searchOpen;onClicked:{app.searchOpen=!app.searchOpen;if(app.searchOpen)search.forceActiveFocus();else {app.query="";search.text="";}}}
                            }
                        }
                        Text {
                            Layout.fillWidth:true;Layout.preferredHeight:33;Layout.topMargin:4
                            visible:!!app.current
                            text:app.current?Qt.formatDateTime(new Date(app.current.modified*1000),"d 'de' MMMM 'de' yyyy, h:mm AP"):""
                            horizontalAlignment:Text.AlignHCenter;color:NotesStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:11
                        }
                        ScrollView {
                            id:editorScroll;Layout.fillWidth:true;Layout.fillHeight:true
                            visible:!!app.current;clip:true
                            TextArea {
                                id:editor
                                property real lastPointerX:0
                                property real lastPointerY:0
                                textFormat:TextEdit.RichText
                                wrapMode:TextEdit.Wrap
                                selectByMouse:true;persistentSelection:true
                                readOnly:!app.current||!!app.current.deleted
                                leftPadding:36;rightPadding:36;topPadding:10;bottomPadding:60
                                font.family:Theme.fontFamily;font.pixelSize:15
                                color:NotesStyle.text;selectionColor:NotesStyle.selection;selectedTextColor:NotesStyle.text
                                placeholderText:"Escribe una nota…";placeholderTextColor:NotesStyle.secondary
                                background:Item{}
                                onTextChanged:app.updateLocal()
                                onLinkActivated: link => {if(link.startsWith("file:")||link.startsWith("https:")||link.startsWith("http:"))Qt.openUrlExternally(link);}
                                TapHandler {
                                    acceptedButtons:Qt.LeftButton
                                    onTapped: (point,button)=>app.toggleCheckAt(point.position.x,point.position.y)
                                }
                                Keys.onPressed:e=>{
                                    if(e.key===Qt.Key_Tab && !(e.modifiers&Qt.ControlModifier)){editor.insert(editor.cursorPosition,"    ");e.accepted=true;}
                                }
                                Keys.onReleased:e=>{
                                    if(e.key===Qt.Key_Return||e.key===Qt.Key_Enter){
                                        const before=editor.getText(0,editor.cursorPosition);
                                        if(before.replace(/[\u2028\u2029]/g,"\n").split("\n").length===2){editor.cursorSelection.font.pixelSize=15;editor.cursorSelection.font.bold=false;}
                                    }
                                }
                            }
                        }
                        Item {
                            Layout.fillWidth:true;Layout.fillHeight:true;visible:!app.current
                            Column {anchors.centerIn:parent;spacing:14;Text{anchors.horizontalCenter:parent.horizontalCenter;text:"Sin notas";font.family:Theme.fontFamily;font.pixelSize:25;font.weight:Font.DemiBold;color:NotesStyle.secondary}NotesButton{anchors.horizontalCenter:parent.horizontalCenter;caption:"Crear nota";text:"Crear nota";ink:NotesStyle.accent;onClicked:app.newNote()}}
                        }
                        Label {Layout.fillWidth:true;Layout.preferredHeight:22;Layout.rightMargin:20;text:app.savedText;horizontalAlignment:Text.AlignRight;color:NotesStyle.secondary;font.pixelSize:10}
                    }
                }
            }
            Rectangle {
                anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:parent.bottom;height:errorLabel.implicitHeight+24
                visible:app.error!=="";color:NotesStyle.panel;z:100
                Text{id:errorLabel;anchors.left:parent.left;anchors.right:retry.left;anchors.margins:12;anchors.verticalCenter:parent.verticalCenter;text:app.error;color:NotesStyle.text;wrapMode:Text.Wrap;font.family:Theme.fontFamily;font.pixelSize:12}
                NotesButton{id:retry;anchors.right:parent.right;anchors.verticalCenter:parent.verticalCenter;caption:"Reintentar";text:"Reintentar guardado";onClicked:{for(const req of Object.values(app.pendingSaves))app.send(req);app.dirty=true;app.flush();}}
            }
            NotesMenu {id:compactFolders;Repeater{model:[{id:"all",name:"Todas las notas"}].concat(app.folders).concat([{id:"trash",name:"Eliminadas"}]);MenuItem{required property var modelData;text:modelData.name;onTriggered:app.chooseFolder(modelData.id)}}}
            NotesMenu {
                id:themeMenu
                MenuItem{text:"Automático";checkable:true;checked:NotesStyle.mode==="auto";onTriggered:NotesStyle.setMode("auto")}
                MenuItem{text:"Claro";checkable:true;checked:NotesStyle.mode==="light";onTriggered:NotesStyle.setMode("light")}
                MenuItem{text:"Oscuro";checkable:true;checked:NotesStyle.mode==="dark";onTriggered:NotesStyle.setMode("dark")}
            }
            NotesMenu {
                id:viewMenu
                MenuItem{text:"Como lista";checkable:true;checked:!app.gallery;onTriggered:{app.flush();app.gallery=false;}}
                MenuItem{text:"Como galería";checkable:true;checked:app.gallery;onTriggered:{app.flush();app.gallery=true;app.galleryEditing=false;}}
                MenuSeparator{}
                MenuItem{text:"Ordenar por…";onTriggered:sortMenu.popup()}
                MenuItem{text:"Agrupar por fecha";checkable:true;checked:app.grouped;onTriggered:app.grouped=!app.grouped}
                MenuItem{text:"Apariencia";onTriggered:themeMenu.popup()}
            }
            NotesMenu {
                id:sortMenu
                MenuItem{text:"Fecha de edición";checkable:true;checked:app.sortBy==="modified";onTriggered:app.sortBy="modified"}
                MenuItem{text:"Fecha de creación";checkable:true;checked:app.sortBy==="created";onTriggered:app.sortBy="created"}
                MenuItem{text:"Título";checkable:true;checked:app.sortBy==="title";onTriggered:app.sortBy="title"}
                MenuSeparator{}
                MenuItem{text:app.sortBy==="title"?"A a Z":"Lo más nuevo primero";checkable:true;checked:app.descending;onTriggered:app.descending=true}
                MenuItem{text:app.sortBy==="title"?"Z a A":"Lo más antiguo primero";checkable:true;checked:!app.descending;onTriggered:app.descending=false}
            }
            NotesMenu {
                id:formatMenu
                MenuItem{text:"Título";onTriggered:app.format("title")}
                MenuItem{text:"Encabezado";onTriggered:app.format("heading")}
                MenuItem{text:"Subtítulo";onTriggered:app.format("subheading")}
                MenuItem{text:"Cuerpo";onTriggered:app.format("body")}
                MenuSeparator{}
                MenuItem{text:"Negrita                 Ctrl+B";onTriggered:app.format("bold")}
                MenuItem{text:"Cursiva                   Ctrl+I";onTriggered:app.format("italic")}
                MenuItem{text:"Subrayado              Ctrl+U";onTriggered:app.format("underline")}
                MenuItem{text:"Tachado";onTriggered:app.format("strike")}
                MenuSeparator{}
                MenuItem{text:"Con viñetas";onTriggered:app.list("ul")}
                MenuItem{text:"Con números";onTriggered:app.list("ol")}
                MenuItem{text:"Lista de tareas";onTriggered:app.list("check")}
                MenuSeparator{}
                MenuItem{text:"Color del texto…";onTriggered:colorDialog.open()}
                MenuItem{text:"Añadir enlace…";onTriggered:{linkText.text="";linkDialog.open();}}
            }
            NotesMenu {
                id:attachmentMenu
                MenuItem{text:"Adjuntar archivo…";onTriggered:attachmentPicker.open()}
                MenuItem{text:"Añadir dibujo…";onTriggered:drawing.open()}
            }
            NotesMenu {
                id:noteMenu
                MenuItem{text:app.current&&app.current.pinned?"Desfijar nota":"Fijar nota";enabled:!!app.current&&!app.current.deleted;onTriggered:app.action({op:"pin",id:app.selected})}
                MenuItem{text:"Mover a carpeta…";enabled:!!app.current&&!app.current.deleted;onTriggered:moveMenu.popup()}
                MenuSeparator{}
                MenuItem{text:"Deshacer";enabled:editor.canUndo;onTriggered:editor.undo()}
                MenuItem{text:"Rehacer";enabled:editor.canRedo;onTriggered:editor.redo()}
                MenuSeparator{}
                MenuItem{text:app.current&&app.current.deleted?"Recuperar nota":"Eliminar nota";enabled:!!app.current;onTriggered:app.action({op:app.current.deleted?"restore":"trash",id:app.selected})}
                MenuItem{text:"Eliminar definitivamente…";visible:!!app.current&&!!app.current.deleted;onTriggered:deleteDialog.open()}
            }
            NotesMenu{id:moveMenu;Repeater{model:app.folders;MenuItem{required property var modelData;text:modelData.name;onTriggered:app.action({op:"move",id:app.selected,folder:modelData.id})}}}
            NotesMenu {
                id:folderMenu
                MenuItem{text:"Nueva carpeta…";onTriggered:{app.editingFolder="";folderName.text="";folderDialog.open();}}
                MenuItem{text:"Renombrar carpeta…";enabled:app.folder!=="all"&&app.folder!=="trash";onTriggered:{app.editingFolder=app.folder;folderName.text=app.folderName;folderDialog.open();}}
                MenuItem{text:"Quitar carpeta";enabled:!["all","trash","notes"].includes(app.folder);onTriggered:app.action({op:"delete-folder",id:app.folder})}
            }
            NotesMenu {
                id:shareMenu
                MenuItem{text:"Copiar texto";onTriggered:{editor.selectAll();editor.copy();editor.deselect();}}
                MenuItem{text:"Exportar como HTML…";onTriggered:exportPicker.open()}
            }
            FileDialog {id:attachmentPicker;title:"Adjuntar archivo";onAccepted:app.action({op:"attach",id:app.selected,path:decodeURIComponent(String(selectedFile).replace(/^file:\/\//,""))})}
            FileDialog {id:exportPicker;title:"Exportar nota";fileMode:FileDialog.SaveFile;nameFilters:["Nota HTML (*.html)"];defaultSuffix:"html";onAccepted:app.action({op:"export",id:app.selected,path:decodeURIComponent(String(selectedFile).replace(/^file:\/\//,""))})}
            ColorDialog {id:colorDialog;selectedColor:NotesStyle.accent;onAccepted:{editor.cursorSelection.color=selectedColor;editor.forceActiveFocus();}}
            Dialog {
                id:folderDialog;popupType:Popup.Item;anchors.centerIn:parent;modal:true;title:app.editingFolder?"Renombrar carpeta":"Nueva carpeta";standardButtons:Dialog.Ok|Dialog.Cancel
                background:Rectangle{radius:16;color:NotesStyle.toolbar;border.color:NotesStyle.line}
                contentItem:TextField{id:folderName;placeholderText:"Nombre";color:NotesStyle.text;selectByMouse:true;onAccepted:folderDialog.accept()}
                onOpened:folderName.forceActiveFocus()
                onAccepted:{if(folderName.text.trim())app.action({op:app.editingFolder?"rename-folder":"folder",id:app.editingFolder,name:folderName.text});}
            }
            Dialog {
                id:linkDialog;popupType:Popup.Item;anchors.centerIn:parent;modal:true;title:"Añadir enlace";standardButtons:Dialog.Ok|Dialog.Cancel
                contentItem:TextField{id:linkText;placeholderText:"https://";selectByMouse:true}
                onAccepted:{if(/^https?:\/\//.test(linkText.text)){const t=app.escapeHtml(editor.selectedText||linkText.text),start=editor.selectionStart;editor.remove(start,editor.selectionEnd);editor.insert(start,'<a href="'+app.escapeHtml(linkText.text)+'">'+t+'</a>');editor.forceActiveFocus();}}
            }
            Dialog {
                id:deleteDialog;popupType:Popup.Item;anchors.centerIn:parent;modal:true;title:"¿Eliminar esta nota definitivamente?";standardButtons:Dialog.Yes|Dialog.Cancel
                Label{text:"Esta acción no se puede deshacer.";color:NotesStyle.text}
                onAccepted:app.action({op:"delete",id:app.selected})
            }
            DrawingPad {id:drawing;onSaveRequested:app.send({op:"drawing",id:app.selected});onSaved:url=>app.insert('<p><img src="'+url+'" width="440"/></p><p></p>')}
        }
    }
}
