//@ pragma UseQApplication
//@ pragma AppId com.ishell.reminders
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.impl as Impl
import Quickshell
import Quickshell.Io
import "apps/reminders"
import "apps/reminders/Dates.js" as Dates

ShellRoot {
    id:app
    property var lists:[]
    property var tasks:[]
    property string selectedList:"reminders"
    property string query:""
    property bool sidebar:true
    property bool columns:false
    property bool showCompleted:false
    property bool ready:false
    property bool closing:false
    property string error:""
    property int serial:0
    property var pending:({})
    property date now:new Date()
    readonly property bool busy:Object.keys(pending).length>0
    readonly property var currentList:lists.find(l=>l.id===selectedList)
    readonly property var smart:[{id:"today",name:"Hoy",color:"#5ca1eb",symbol:"calendar"},{id:"scheduled",name:"Programados",color:"#eb777a",symbol:"calendar"},{id:"all",name:"Todos",color:"#666666",symbol:"tray.fill"},{id:"flagged",name:"Con indicador",color:"#f2ab70",symbol:"flag.fill"},{id:"completed",name:"Completados",color:"#90999d",symbol:"checkmark"}]
    readonly property color listColor:query?RemindersStyle.accent:currentList?currentList.color:(smart.find(s=>s.id===selectedList)||smart[2]).color
    readonly property string listTitle:query?"Resultados de búsqueda":currentList?currentList.name:(smart.find(s=>s.id===selectedList)||smart[2]).name
    readonly property var filtered:tasks.filter(t=>matches(t,selectedList)&&(!query||(t.title+" "+t.notes+" "+t.tags).toLocaleLowerCase().includes(query.toLocaleLowerCase())))
    readonly property var shown:filtered.filter(t=>selectedList==="completed"||showCompleted||!t.completed)
    readonly property int completedCount:filtered.filter(t=>t.completed).length
    readonly property int activeCount:filtered.filter(t=>!t.completed).length
    readonly property var groups:{const keys=[];for(const t of shown){const key=currentList?t.section:(lists.find(l=>l.id===t.list_id)||{name:""}).name;if(!keys.includes(key))keys.push(key);}return keys.length?keys:[""];}
    function matches(t,id){
        if(id==="all")return true;
        if(id==="today")return t.due!==""&&t.due.substring(0,10)<=Dates.day(now);
        if(id==="scheduled")return t.due!=="";
        if(id==="flagged")return !!t.flagged;
        if(id==="completed")return !!t.completed;
        return t.list_id===id;
    }
    function count(id){return tasks.filter(t=>matches(t,id)&&(id==="completed"||!t.completed)).length;}
    function pick(id){selectedList=id;query="";search.text="";}
    function send(r){
        if(!store.running){error="El guardado no está disponible. Conserva tus cambios abiertos.";return;}
        r.request=++serial;pending=Object.assign({},pending,{[String(r.request)]:r});store.write(JSON.stringify(r)+"\n");
    }
    function receive(r){
        const request=pending[String(r.request)]||{};
        const left=Object.assign({},pending);delete left[String(r.request)];pending=left;
        if(!r.ok){error=r.error||"No se pudo guardar.";if(closing){closing=false;window.visible=true;}return;}
        ready=true;error="";tasks=r.tasks;lists=r.lists;
        if(r.op==="save"&&!request.keep_details)details.close();
        if(r.op==="list-delete")listPopup.close();
        if(r.op==="list-save"){listPopup.close();pick(r.selected);}
        if(!currentList&&!smart.some(s=>s.id===selectedList))pick(lists[0].id);
        if(closing&&!busy)Qt.quit();
    }
    function grouped(key){return shown.filter(t=>(currentList?t.section:(lists.find(l=>l.id===t.list_id)||{name:""}).name)===key).sort((a,b)=>{
        const pa=a.parent_id||a.id,pb=b.parent_id||b.id;
        const ta=tasks.find(t=>t.id===pa)||a,tb=tasks.find(t=>t.id===pb)||b;
        return pa===pb?(a.parent_id?1:-1):ta.created.localeCompare(tb.created);
    });}
    function newTask(){draftTitle.forceActiveFocus();}
    function create(title){
        if(!title.trim())return;
        const r={op:"save",title:title,list_id:currentList?currentList.id:lists[0].id};
        if(selectedList==="today")r.due=Dates.day(now)+"T09:00";
        if(selectedList==="flagged")r.flagged=1;
        send(r);draftTitle.text="";
    }
    function edit(t){
        details.editId=t.id;details.parentId=t.parent_id||"";editTitle.text=t.title;editNotes.text=t.notes;editUrl.text=t.url;dateCheck.checked=!!t.due;timeCheck.checked=!!t.has_time;dueDate.text=t.due?Dates.displayDate(t.due.substring(0,10)):Dates.displayDate(Dates.day(now));dueTime.text=t.due?Dates.time(t.due):"9:00 AM";flagCheck.checked=!!t.flagged;priority.currentIndex=t.priority;repeatInput.currentIndex=["none","daily","weekly","monthly","yearly"].indexOf(t.repeat);editTags.text=t.tags;sectionInput.text=t.section;listInput.currentIndex=Math.max(0,lists.findIndex(l=>l.id===t.list_id));details.open();
    }
    function saveDetails(){
        const date=Dates.isoDate(dueDate.text),time=Dates.isoTime(dueTime.text);
        if(dateCheck.checked&&(!date||(timeCheck.checked&&!time))){error="Revisa la fecha y usa una hora como 3:30 PM.";return;}
        send({op:"save",id:details.editId,title:editTitle.text,notes:editNotes.text,url:editUrl.text,due:dateCheck.checked?date+"T"+(timeCheck.checked?time:"09:00"):"",has_time:dateCheck.checked&&timeCheck.checked?1:0,list_id:lists[listInput.currentIndex].id,flagged:flagCheck.checked?1:0,priority:priority.currentIndex,repeat:["none","daily","weekly","monthly","yearly"][repeatInput.currentIndex],tags:editTags.text,section:sectionInput.text});
    }
    Timer{interval:60000;running:true;repeat:true;onTriggered:app.now=new Date()}
    IpcHandler{target:"reminders";function show():void{window.visible=true;scene.forceActiveFocus();}function refresh():void{app.send({op:"list"});}}
    Timer{interval:2000;running:window.visible;repeat:true;onTriggered:if(!app.busy)app.send({op:"list"});}
    Process {
        id:store;command:["python3",Quickshell.shellPath("scripts/reminders-store.py")];stdinEnabled:true;running:true
        onStarted:app.send({op:"list"})
        stdout:SplitParser{onRead:data=>{try{app.receive(JSON.parse(data));}catch(e){app.error="No se pudo leer la biblioteca.";}}}
        onExited:{app.error="El guardado se detuvo. Vuelve a abrir Reminders antes de editar.";}
    }
    FloatingWindow {
        id:window;title:"Reminders";implicitWidth:1000;implicitHeight:720;minimumSize:Qt.size(680,520);visible:true;color:RemindersStyle.canvas
        onClosed:{if(app.busy)app.closing=true;else Qt.quit();}
        Control {
            id:scene;anchors.fill:parent;font.family:Theme.fontFamily;font.pixelSize:13
            background:Rectangle{color:RemindersStyle.canvas}
            palette.text:RemindersStyle.text;palette.windowText:RemindersStyle.text;palette.buttonText:RemindersStyle.text;palette.base:RemindersStyle.canvas;palette.window:RemindersStyle.canvas;palette.button:RemindersStyle.capsule;palette.highlight:RemindersStyle.accent
            Shortcut{sequence:"Ctrl+N";onActivated:app.newTask()}
            Shortcut{sequence:"Ctrl+F";onActivated:search.forceActiveFocus()}
            RowLayout {
                anchors.fill:parent;spacing:0
                Rectangle {
                    visible:app.sidebar;Layout.preferredWidth:window.width<850?270:300;Layout.fillHeight:true;Layout.margins:8;radius:20;color:RemindersStyle.sidebar
                    ColumnLayout {
                        anchors.fill:parent;anchors.margins:14;spacing:10
                        RowLayout{Layout.fillWidth:true;Item{Layout.fillWidth:true}RemindersButton{symbol:"plus";text:"Añadir lista";onClicked:{listPopup.editId="";listName.text="";listPopup.open();}}RemindersButton{symbol:"sidebar.left";text:"Ocultar barra lateral";onClicked:app.sidebar=false}}
                        GridLayout {
                            columns:2;columnSpacing:6;rowSpacing:6;Layout.fillWidth:true
                            Repeater {
                                model:app.smart
                                delegate:AbstractButton {
                                    id:tile;required property var modelData;Layout.fillWidth:true;implicitHeight:64;hoverEnabled:true;Accessible.name:modelData.name+", "+app.count(modelData.id)
                                    background:Rectangle{radius:11;color:tile.modelData.color;opacity:tile.down?0.75:tile.hovered?0.9:1;border.width:app.selectedList===tile.modelData.id?2:0;border.color:RemindersStyle.dark?"#cccccc":"#dedede"}
                                    contentItem:Item {
                                        Impl.IconImage{x:10;y:9;width:21;height:21;source:Qt.resolvedUrl("assets/reminders/"+tile.modelData.symbol+".png");color:"white"}
                                        Text{anchors.right:parent.right;anchors.rightMargin:10;y:7;text:app.count(tile.modelData.id);font.family:Theme.fontFamily;font.pixelSize:21;font.bold:true;color:"white"}
                                        Text{x:10;y:40;text:tile.modelData.name;font.family:Theme.fontFamily;font.pixelSize:12;font.weight:Font.DemiBold;color:"white"}
                                    }
                                    onClicked:app.pick(modelData.id)
                                }
                            }
                        }
                        Text{Layout.topMargin:16;Layout.leftMargin:8;text:"Mis listas";color:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12}
                        ListView {
                            Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:2;model:app.lists
                            delegate:AbstractButton {
                                id:listRow;required property var modelData;width:ListView.view.width;implicitHeight:38;hoverEnabled:true;Accessible.name:modelData.name
                                background:Rectangle{radius:8;color:app.selectedList===listRow.modelData.id?RemindersStyle.accent:listRow.hovered?RemindersStyle.hover:"transparent"}
                                contentItem:RowLayout {
                                    spacing:10
                                    Rectangle{Layout.preferredWidth:25;Layout.preferredHeight:25;radius:13;color:listRow.modelData.color;Impl.IconImage{anchors.centerIn:parent;width:16;height:16;source:Qt.resolvedUrl("assets/reminders/list.bullet.png");color:"white"}}
                                    Text{Layout.fillWidth:true;text:listRow.modelData.name;color:app.selectedList===listRow.modelData.id?"white":RemindersStyle.text;font.family:Theme.fontFamily;font.pixelSize:13;elide:Text.ElideRight}
                                    Text{text:app.count(listRow.modelData.id);color:app.selectedList===listRow.modelData.id?"#dddddd":RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12}
                                }
                                onClicked:app.pick(modelData.id)
                                TapHandler{acceptedButtons:Qt.RightButton;onTapped:{listPopup.editId=listRow.modelData.id;listName.text=listRow.modelData.name;listPopup.tint=listRow.modelData.color;listPopup.open();}}
                            }
                        }
                        RemindersButton{caption:"Añadir lista";symbol:"";text:"Añadir lista";onClicked:{listPopup.editId="";listName.text="";listPopup.open();}}
                    }
                }
                ColumnLayout {
                    Layout.fillWidth:true;Layout.fillHeight:true;Layout.leftMargin:8;Layout.rightMargin:20;spacing:0
                    RowLayout {
                        Layout.fillWidth:true;Layout.preferredHeight:48
                        RemindersButton{visible:!app.sidebar;symbol:"sidebar.left";text:"Mostrar barra lateral";onClicked:app.sidebar=true}
                        Item{Layout.fillWidth:true}
                        RemindersButton{symbol:app.columns?"list.bullet":"square.grid.2x2";text:app.columns?"Ver como lista":"Ver como columnas";onClicked:app.columns=!app.columns}
                        RemindersButton{symbol:"ellipsis.circle";text:"Opciones";onClicked:options.popup()}
                        RemindersButton{symbol:"plus";text:"Nuevo recordatorio";onClicked:app.newTask()}
                        RemindersField{id:search;Layout.preferredWidth:Math.min(220,window.width/4);placeholderText:"Buscar";onTextEdited:app.query=text;Keys.onEscapePressed:{text="";app.query="";}}
                    }
                    RowLayout {
                        Layout.fillWidth:true;Layout.topMargin:5;Layout.bottomMargin:14
                        Text{Layout.fillWidth:true;text:app.listTitle;color:app.listColor;font.family:Theme.fontFamily;font.pixelSize:34;font.weight:Font.Bold;elide:Text.ElideRight}
                        Text{text:app.selectedList==="completed"?app.completedCount:app.activeCount;color:app.listColor;font.family:Theme.fontFamily;font.pixelSize:34}
                    }
                    RowLayout {
                        Layout.fillWidth:true;Layout.bottomMargin:8
                        Text{text:app.completedCount+" completados";color:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12}
                        RemindersButton{visible:!!app.currentList&&app.completedCount>0;caption:"Borrar";text:"Borrar completados de esta lista";implicitHeight:24;ink:app.listColor;onClicked:clearDialog.open()}
                        Item{Layout.fillWidth:true}
                        RemindersButton{visible:app.selectedList!=="completed";caption:app.showCompleted?"Ocultar":"Mostrar";text:"Mostrar u ocultar completados";implicitHeight:24;ink:app.listColor;onClicked:app.showCompleted=!app.showCompleted}
                    }
                    Rectangle{Layout.fillWidth:true;height:1;color:RemindersStyle.line;opacity:0.5}
                    ScrollView {
                        id:taskScroll;Layout.fillWidth:true;Layout.fillHeight:true;clip:true
                        contentWidth:app.columns?Math.max(availableWidth,app.groups.length*260):availableWidth
                        contentHeight:taskGroups.implicitHeight
                        Flow {
                            id:taskGroups;width:taskScroll.contentWidth;spacing:app.columns?16:0;flow:app.columns?Flow.LeftToRight:Flow.TopToBottom
                            Repeater {
                                model:app.groups
                                delegate:Column {
                                    id:group;required property string modelData;width:app.columns?244:taskGroups.width;spacing:app.columns?5:0
                                    Text{visible:group.modelData!=="";width:parent.width;height:visible?34:0;text:group.modelData;color:RemindersStyle.text;font.family:Theme.fontFamily;font.pixelSize:16;font.bold:true;verticalAlignment:Text.AlignVCenter;elide:Text.ElideRight}
                                    Repeater {
                                        model:app.grouped(group.modelData)
                                        delegate:ReminderRow {
                                            required property var modelData;width:group.width;task:modelData;tint:app.listColor;columnMode:app.columns
                                            onToggleTask:ident=>app.send({op:"toggle",id:ident})
                                            onEditTask:task=>app.edit(task)
                                            onRenameTask:(ident,title)=>app.send({op:"save",id:ident,title:title})
                                        }
                                    }
                                }
                            }
                            RowLayout {
                                width:app.columns?244:taskGroups.width;spacing:10
                                Rectangle{width:17;height:17;radius:9;color:"transparent";border.width:1;border.color:RemindersStyle.secondary;opacity:0.5}
                                TextField{id:draftTitle;Layout.fillWidth:true;implicitHeight:36;placeholderText:app.shown.length?"":"Nuevo recordatorio";placeholderTextColor:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:14;color:RemindersStyle.text;selectByMouse:true;background:Item{}onAccepted:app.create(text)}
                                RemindersButton{visible:draftTitle.text.trim()!=="";symbol:"plus";text:"Guardar recordatorio";onClicked:app.create(draftTitle.text)}
                            }
                        }
                    }
                    Text{visible:app.error!=="";Layout.fillWidth:true;text:app.error;wrapMode:Text.Wrap;color:"#ff453a";font.family:Theme.fontFamily;font.pixelSize:12;bottomPadding:10}
                }
            }
            RemindersMenu {
                id:options
                MenuItem{text:app.columns?"Ver como lista":"Ver como columnas";onTriggered:app.columns=!app.columns}
                MenuSeparator{}
                MenuItem{text:"Automático";checkable:true;checked:RemindersStyle.mode==="auto";onTriggered:RemindersStyle.setMode("auto")}
                MenuItem{text:"Claro";checkable:true;checked:RemindersStyle.mode==="light";onTriggered:RemindersStyle.setMode("light")}
                MenuItem{text:"Oscuro";checkable:true;checked:RemindersStyle.mode==="dark";onTriggered:RemindersStyle.setMode("dark")}
            }
            Popup {
                id:details;popupType:Popup.Item;width:390;height:Math.min(implicitHeight,scene.height-30);anchors.centerIn:parent;padding:14;focus:true;closePolicy:app.busy?Popup.NoAutoClose:Popup.CloseOnEscape|Popup.CloseOnPressOutside
                property string editId:""
                property string parentId:""
                background:Rectangle{radius:20;color:RemindersStyle.toolbar;border.color:RemindersStyle.line}
                contentItem:ScrollView {
                    implicitHeight:detailFields.implicitHeight;clip:true
                    ColumnLayout {
                        id:detailFields;width:details.availableWidth;spacing:10
                        Rectangle {
                            Layout.fillWidth:true;implicitHeight:identity.implicitHeight+16;radius:13;color:RemindersStyle.hover
                            ColumnLayout {
                                id:identity;anchors.fill:parent;anchors.margins:8;spacing:4
                                RemindersField{id:editTitle;Layout.fillWidth:true;font.pixelSize:20;font.bold:true;placeholderText:"Título";background:Item{}}
                                TextArea{id:editNotes;Layout.fillWidth:true;implicitHeight:Math.max(28,contentHeight+8);placeholderText:"Notas";placeholderTextColor:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:13;color:RemindersStyle.text;wrapMode:TextEdit.Wrap;selectByMouse:true;background:Item{}}
                                Rectangle{Layout.fillWidth:true;height:1;color:RemindersStyle.line}
                                RemindersField{id:editUrl;Layout.fillWidth:true;placeholderText:"URL";background:Item{}}
                            }
                        }
                        Text{text:"Fecha y hora";color:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12;font.bold:true}
                        Rectangle {
                            Layout.fillWidth:true;implicitHeight:datesGrid.implicitHeight+16;radius:13;color:RemindersStyle.hover
                            GridLayout {
                                id:datesGrid;anchors.fill:parent;anchors.margins:8;columns:2;rowSpacing:6
                                RemindersSwitch{id:dateCheck;text:"Fecha"}
                                RemindersDateField{id:dueDate;Layout.fillWidth:true;enabled:dateCheck.checked}
                                RemindersSwitch{id:timeCheck;text:"Hora";enabled:dateCheck.checked}
                                RemindersField{id:dueTime;Layout.fillWidth:true;enabled:dateCheck.checked&&timeCheck.checked;placeholderText:"9:00 AM"}
                                Text{text:"Repetir";color:RemindersStyle.text;font.pixelSize:12}
                                RemindersCombo{id:repeatInput;Layout.fillWidth:true;model:["Nunca","Cada día","Cada semana","Cada mes","Cada año"]}
                            }
                        }
                        Text{text:"Organización";color:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12;font.bold:true}
                        Rectangle {
                            Layout.fillWidth:true;implicitHeight:orgGrid.implicitHeight+16;radius:13;color:RemindersStyle.hover
                            GridLayout {
                                id:orgGrid;anchors.fill:parent;anchors.margins:8;columns:2;rowSpacing:6
                                Text{text:"Lista";color:RemindersStyle.text;font.pixelSize:12}
                                RemindersCombo{id:listInput;Layout.fillWidth:true;model:app.lists;textRole:"name";enabled:!details.parentId}
                                Text{text:"Sección";color:RemindersStyle.text;font.pixelSize:12}
                                RemindersField{id:sectionInput;Layout.fillWidth:true;placeholderText:"Ninguna"}
                                Text{text:"Etiquetas";color:RemindersStyle.text;font.pixelSize:12}
                                RemindersField{id:editTags;Layout.fillWidth:true;placeholderText:"#personal"}
                                RemindersSwitch{id:flagCheck;text:"Indicador";Layout.columnSpan:2}
                                Text{text:"Prioridad";color:RemindersStyle.text;font.pixelSize:12}
                                RemindersCombo{id:priority;Layout.fillWidth:true;model:["Ninguna","Baja","Media","Alta"]}
                            }
                        }
                        RowLayout {
                            visible:!details.parentId;Layout.fillWidth:true
                            RemindersField{id:subtaskTitle;Layout.fillWidth:true;placeholderText:"Añadir subtarea";onAccepted:if(text.trim()){app.send({op:"save",title:text,keep_details:true,parent_id:details.editId,list_id:app.tasks.find(t=>t.id===details.editId).list_id});text="";}}
                            RemindersButton{symbol:"plus";text:"Añadir subtarea";enabled:subtaskTitle.text.trim()!=="";onClicked:{app.send({op:"save",title:subtaskTitle.text,keep_details:true,parent_id:details.editId,list_id:app.tasks.find(t=>t.id===details.editId).list_id});subtaskTitle.text="";}}
                        }
                        Text{visible:app.error!=="";Layout.fillWidth:true;text:app.error;wrapMode:Text.Wrap;color:"#ff453a";font.pixelSize:12}
                        RowLayout {
                            Layout.fillWidth:true
                            RemindersButton{caption:"Eliminar";text:"Eliminar recordatorio";ink:"#ff453a";enabled:!app.busy;onClicked:deleteDialog.open()}
                            Item{Layout.fillWidth:true}
                            RemindersButton{caption:"Cancelar";text:"Cancelar cambios";onClicked:details.close()}
                            RemindersButton{id:saveDetailsButton;caption:"Listo";text:"Guardar detalles";ink:app.listColor;enabled:!app.busy;onClicked:app.saveDetails()}
                        }
                    }
                }
            }
            Popup {
                id:listPopup;popupType:Popup.Item;anchors.centerIn:parent;width:310;padding:18;modal:true;focus:true
                property string editId:""
                property string tint:"#007aff"
                background:Rectangle{radius:18;color:RemindersStyle.toolbar;border.color:RemindersStyle.line}
                ColumnLayout {
                    width:parent.width;spacing:12
                    Text{text:listPopup.editId?"Información de la lista":"Nueva lista";font.family:Theme.fontFamily;font.pixelSize:18;font.bold:true;color:RemindersStyle.text}
                    RemindersField{id:listName;Layout.fillWidth:true;placeholderText:"Nombre"}
                    Row{spacing:12;Repeater{model:["#007aff","#ff3b30","#ff9500","#34c759","#af52de","#a2845e"];delegate:AbstractButton{required property string modelData;implicitWidth:30;implicitHeight:30;Accessible.name:"Color "+modelData;background:Rectangle{radius:15;color:parent.modelData;border.width:listPopup.tint===parent.modelData?3:0;border.color:RemindersStyle.text}onClicked:listPopup.tint=modelData}}}
                    Text{visible:app.error!=="";Layout.fillWidth:true;text:app.error;wrapMode:Text.Wrap;color:"#ff453a";font.pixelSize:12}
                    RowLayout{Layout.fillWidth:true;RemindersButton{visible:listPopup.editId!=="";caption:"Quitar";text:"Quitar lista vacía";onClicked:app.send({op:"list-delete",id:listPopup.editId})}Item{Layout.fillWidth:true}RemindersButton{caption:"Cancelar";text:"Cancelar";onClicked:listPopup.close()}RemindersButton{caption:"Listo";text:"Guardar lista";onClicked:app.send({op:"list-save",id:listPopup.editId,name:listName.text,color:listPopup.tint})}}
                }
            }
            Dialog{id:deleteDialog;popupType:Popup.Item;anchors.centerIn:parent;modal:true;title:"¿Eliminar el recordatorio y sus subtareas?";standardButtons:Dialog.Yes|Dialog.Cancel;onAccepted:{app.send({op:"delete",id:details.editId});details.close();}}
            Dialog{id:clearDialog;popupType:Popup.Item;anchors.centerIn:parent;modal:true;title:"¿Borrar los completados de esta lista?";standardButtons:Dialog.Yes|Dialog.Cancel;onAccepted:app.send({op:"clear-completed",list_id:app.selectedList})}
        }
    }
}
