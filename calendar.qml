//@ pragma UseQApplication
//@ pragma AppId com.ishell.calendar
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.impl as Impl
import Quickshell
import Quickshell.Io
import "apps/calendar"
import "apps/calendar/Calendar.js" as Dates

ShellRoot {
    id:app
    property date now:new Date()
    property date focusDate:new Date()
    property date selectedDate:new Date()
    property date miniDate:new Date()
    property string view:"month"
    property bool sidebar:true
    property bool searchOpen:false
    property string query:""
    readonly property int firstDay:CalendarStyle.weekStart
    property var calendars:[]
    property var events:[]
    property var instances:[]
    property bool ready:false
    property bool busy:false
    property bool closing:false
    property var pending:({})
    property string error:""
    property string glassPath:""
    property int serial:0
    property bool reducedMotion:Quickshell.env("ISHELL_REDUCED_MOTION")==="1"
    readonly property bool todayInRange:Dates.day(now)>=Dates.day(rangeStart)&&Dates.day(now)<Dates.day(rangeEnd)
    readonly property real hourHeight:Math.max(28,(views.height-64)/12)
    readonly property var bandLayout:view==="month"?Dates.monthBands(visibleInstances,rangeStart,Dates.rows(focusDate,firstDay)):{bars:[],counts:[]}
    readonly property var locale:Qt.locale("es_CR")
    readonly property date rangeStart:view==="year"?new Date(focusDate.getFullYear(),0,1,12):view==="month"?Dates.weekStart(Dates.monthStart(focusDate),firstDay):view==="week"?Dates.weekStart(focusDate,firstDay):focusDate
    readonly property date rangeEnd:Dates.add(rangeStart,view==="year"?(new Date(focusDate.getFullYear()+1,0,1)-new Date(focusDate.getFullYear(),0,1))/86400000:view==="month"?42:view==="week"?7:1)
    readonly property var visibleInstances:instances.filter(e=>{const c=calendars.find(c=>c.id===e.calendar_id);return c&&c.visible;})
    readonly property var searchResults:events.filter(e=>{const c=calendars.find(c=>c.id===e.calendar_id);return c&&c.visible&&(!query||(e.title+" "+e.location+" "+e.notes).toLocaleLowerCase().includes(query.toLocaleLowerCase()));})
    function send(req) {
        if(!store.running){error="El guardado no está disponible. Conserva esta ventana abierta.";return;}
        req.from=Dates.day(rangeStart);req.to=Dates.day(rangeEnd);req.request=++serial;
        pending[String(req.request)]=req;busy=true;store.write(JSON.stringify(req)+"\n");
    }
    function refresh() {if(ready)send({op:"list"});}
    function receive(r) {
        delete pending[String(r.request)];busy=Object.keys(pending).length>0;
        if(!r.ok){error=r.error||"No se pudo guardar el evento.";if(closing){closing=false;window.visible=true;}return;}
        error="";ready=true;calendars=r.calendars;events=r.events;glassPath=r.glass||"";
        if(r.from===Dates.day(rangeStart)&&r.to===Dates.day(rangeEnd))instances=r.instances;else refresh();
        if(r.op==="save"||r.op==="delete"){eventPopup.saving=false;eventPopup.close();}
        if(r.op==="calendar"||r.op==="delete-calendar")calendarPopup.close();
        if(closing&&!busy)Qt.quit();
    }
    function cal(id) {return calendars.find(c=>c.id===id)||{name:"Personal",color:"#3498db"};}
    function eventsFor(d) {return visibleInstances.filter(e=>Dates.hits(e,d)).sort((a,b)=>b.all_day-a.all_day||a.occurrence.localeCompare(b.occurrence));}
    function go(d) {focusDate=d;selectedDate=d;miniDate=d;}
    function navigate(amount) {
        if(view==="year")go(new Date(focusDate.getFullYear()+amount,focusDate.getMonth(),1,12));
        else if(view==="month")go(new Date(focusDate.getFullYear(),focusDate.getMonth()+amount,1,12));
        else go(Dates.add(focusDate,amount*(view==="week"?7:1)));
    }
    function setView(v) {view=v;}
    function openEvent(e,anchor) {
        eventPopup.editId=e?e.id:"";eventPopup.datesExpanded=!e;
        eventPopup.repeating=e?e.repeat!=="none":false;
        titleInput.text=e?e.title:"";locationInput.text=e?e.location:"";notesInput.text=e?e.notes:"";
        const d=Dates.day(selectedDate),start=e?e.start:d+"T09:00",end=e?e.end:d+"T10:00";
        startDate.text=Dates.displayDate(start.substring(0,10));startTime.text=Dates.time(start);
        endDate.text=Dates.displayDate(end.substring(0,10));endTime.text=Dates.time(end);
        allDay.checked=e?!!e.all_day:false;
        if(e&&e.all_day)endDate.text=Dates.displayDate(Dates.day(Dates.add(Dates.date(Dates.isoDate(endDate.text)),-1)));
        repeatInput.currentIndex=["none","daily","weekly","monthly","yearly"].indexOf(e?e.repeat:"none");
        untilInput.text=e?Dates.displayDate(e.until):"";
        calendarInput.currentIndex=e?Math.max(0,calendars.findIndex(c=>c.id===e.calendar_id)):0;
        eventPopup.x=Math.max(8,Math.min(scene.width-eventPopup.width-8,scene.width/2-eventPopup.width/2));
        eventPopup.y=Math.max(58,Math.min(scene.height-eventPopup.height-8,100));
        if(anchor){const p=anchor.mapToItem(scene,anchor.width,0);eventPopup.x=Math.max(8,Math.min(scene.width-eventPopup.width-8,p.x+8));eventPopup.y=Math.max(58,Math.min(scene.height-eventPopup.height-8,p.y));}
        glassTexture.scheduleUpdate();eventPopup.open();titleInput.forceActiveFocus();
    }
    function newAt(d,hour,anchor) {
        selectedDate=d;openEvent(null,anchor);
        if(hour!==undefined){startTime.text=Dates.clock(Math.floor(hour),Math.floor(hour%1*4)*15);const end=new Date(d.getFullYear(),d.getMonth(),d.getDate(),Math.floor(hour),Math.floor(hour%1*4)*15+60);endDate.text=Dates.displayDate(Dates.day(end));endTime.text=Dates.clock(end.getHours(),end.getMinutes());}
    }
    function saveEvent() {
        if(eventPopup.saving)return;
        const from=Dates.isoDate(startDate.text),to=Dates.isoDate(endDate.text);
        if(!from||!to||(untilInput.text.trim()&&!Dates.isoDate(untilInput.text))){error="Revisa las fechas del evento.";return;}
        const fromTime=Dates.isoTime(startTime.text),toTime=Dates.isoTime(endTime.text);
        if(!allDay.checked&&(!fromTime||!toTime)){error="Usa horas como 9:00 AM o 3:30 PM.";return;}
        let start=from+"T"+(allDay.checked?"00:00":fromTime),end=to+"T"+(allDay.checked?"00:00":toTime);
        if(allDay.checked)end=Dates.day(Dates.add(Dates.date(to),1))+"T00:00";
        eventPopup.saving=true;
        send({op:"save",id:eventPopup.editId,title:titleInput.text,location:locationInput.text,notes:notesInput.text,start:start,end:end,all_day:allDay.checked,repeat:["none","daily","weekly","monthly","yearly"][repeatInput.currentIndex],until:Dates.isoDate(untilInput.text),calendar_id:calendars[calendarInput.currentIndex]?calendars[calendarInput.currentIndex].id:"personal"});
    }
    function calendarEdit(c) {calendarPopup.editId=c?c.id:"";calendarName.text=c?c.name:"";calendarPopup.color=c?c.color:"#3498db";calendarPopup.open();calendarName.forceActiveFocus();}
    function blocks(d) {
        const lower=new Date(d.getFullYear(),d.getMonth(),d.getDate()),upper=new Date(d.getFullYear(),d.getMonth(),d.getDate()+1);
        return Dates.lanes(eventsFor(d).filter(e=>!e.all_day).map(e=>{
            const a=new Date(e.occurrence),b=new Date(e.finish),x=Math.max(a,lower),y=Math.min(b,upper);
            const start=new Date(x),end=new Date(y);
            const top=(x===lower.getTime()?0:start.getHours()+start.getMinutes()/60)*hourHeight;
            const bottom=(y===upper.getTime()?24:end.getHours()+end.getMinutes()/60)*hourHeight;
            return {event:e,y:top,h:Math.max(16,bottom-top)};
        }));
    }
    onViewChanged:refresh()
    onFocusDateChanged:refresh()
    onFirstDayChanged:refresh()
    Timer{interval:60000;running:true;repeat:true;onTriggered:app.now=new Date()}
    IpcHandler {target:"calendar";function show():void {window.visible=true;scene.forceActiveFocus();}function refresh():void {app.refresh();}}
    Timer{interval:2000;running:window.visible;repeat:true;onTriggered:if(!app.busy)app.refresh();}
    Process {
        id:store;command:["python3",Quickshell.shellPath("scripts/calendar-store.py")];stdinEnabled:true;running:true
        onStarted:app.send({op:"list"})
        stdout:SplitParser{onRead:data=>{try{const r=JSON.parse(data);if(!r.ok)eventPopup.saving=false;app.receive(r);}catch(e){app.error="No se pudo leer el calendario.";}}}
        onExited:(code,status)=>{app.busy=false;app.error="El guardado se detuvo. Vuelve a abrir Calendar antes de editar.";}
    }
    FloatingWindow {
        id:window;title:"Calendar";implicitWidth:1160;implicitHeight:760;minimumSize:Qt.size(680,520);color:CalendarStyle.canvas;visible:true
        onClosed:{if(app.busy)app.closing=true;else Qt.quit();}
        Control {
            id:scene;anchors.fill:parent
            background:Rectangle{color:CalendarStyle.canvas}
            palette.window:CalendarStyle.canvas;palette.base:CalendarStyle.canvas;palette.text:CalendarStyle.text;palette.windowText:CalendarStyle.text;palette.buttonText:CalendarStyle.text;palette.button:CalendarStyle.capsule;palette.highlight:CalendarStyle.accent;palette.highlightedText:"white"
            font.family:Theme.fontFamily;font.pixelSize:13
            Shortcut{sequence:"Ctrl+N";onActivated:app.newAt(app.selectedDate)}
            Shortcut{sequence:"Ctrl+F";onActivated:{app.searchOpen=true;search.forceActiveFocus();}}
            Shortcut{sequence:"Ctrl+T";onActivated:app.go(new Date())}
            Shortcut{sequence:"Ctrl+1";onActivated:app.setView("day")}
            Shortcut{sequence:"Ctrl+2";onActivated:app.setView("week")}
            Shortcut{sequence:"Ctrl+3";onActivated:app.setView("month")}
            Shortcut{sequence:"Ctrl+4";onActivated:app.setView("year")}
            Shortcut{sequence:"Ctrl+Left";enabled:!eventPopup.opened;onActivated:app.navigate(-1)}
            Shortcut{sequence:"Ctrl+Right";enabled:!eventPopup.opened;onActivated:app.navigate(1)}
            RowLayout {
                id:mainSurface;anchors.fill:parent;spacing:0
                Rectangle {
                    id:side;visible:app.sidebar&&window.width>=780;Layout.preferredWidth:192;Layout.fillHeight:true;color:CalendarStyle.sidebar
                    ColumnLayout {
                        anchors.fill:parent;anchors.margins:12;spacing:9
                        RowLayout{Layout.preferredHeight:42;Layout.fillWidth:true;CalendarButton{symbol:"sidebar.left";text:"Ocultar calendarios";onClicked:app.sidebar=false}Item{Layout.fillWidth:true}CalendarButton{symbol:"ellipsis.circle";text:"Opciones";onClicked:settingsMenu.popup()}}
                        Text{text:"En mi PC";Layout.leftMargin:5;font.family:Theme.fontFamily;font.pixelSize:11;font.weight:Font.DemiBold;color:CalendarStyle.secondary}
                        Repeater {
                            model:app.calendars
                            delegate:AbstractButton {
                                id:calendarRow;required property var modelData
                                Layout.fillWidth:true;implicitHeight:29;hoverEnabled:true
                                Accessible.name:modelData.name
                                background:Rectangle{radius:7;color:calendarRow.hovered?CalendarStyle.hover:"transparent";border.width:calendarRow.activeFocus?1:0;border.color:CalendarStyle.accent}
                                contentItem:RowLayout {
                                    spacing:9
                                    Rectangle {Layout.leftMargin:5;width:13;height:13;radius:3;color:calendarRow.modelData.visible?calendarRow.modelData.color:"transparent";border.width:1;border.color:calendarRow.modelData.color;Text{anchors.centerIn:parent;text:"✓";font.pixelSize:11;color:"white";visible:!!calendarRow.modelData.visible}}
                                    Text{text:calendarRow.modelData.name;Layout.fillWidth:true;elide:Text.ElideRight;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:13}
                                    CalendarButton{symbol:"ellipsis.circle";implicitWidth:26;implicitHeight:26;text:"Editar calendario";opacity:calendarRow.hovered?1:0;onClicked:app.calendarEdit(calendarRow.modelData)}
                                }
                                onClicked:app.send({op:"toggle",id:modelData.id})
                            }
                        }
                        Item{Layout.fillHeight:true}
                        Rectangle{Layout.fillWidth:true;height:1;color:CalendarStyle.line;opacity:0.45}
                        RowLayout {
                            Layout.fillWidth:true
                            CalendarButton{symbol:"chevron.left";vector:true;text:"Mes anterior";implicitWidth:24;onClicked:app.miniDate=new Date(app.miniDate.getFullYear(),app.miniDate.getMonth()-1,1,12)}
                            Text{Layout.fillWidth:true;text:app.miniDate.toLocaleDateString(app.locale,"MMMM yyyy");horizontalAlignment:Text.AlignHCenter;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:11}
                            CalendarButton{symbol:"chevron.right";vector:true;text:"Mes siguiente";implicitWidth:24;onClicked:app.miniDate=new Date(app.miniDate.getFullYear(),app.miniDate.getMonth()+1,1,12)}
                        }
                        MiniMonth{Layout.fillWidth:true;month:app.miniDate;selectedDate:app.selectedDate;firstDay:app.firstDay;titleVisible:false;dayHeight:21;onPicked:d=>app.go(d)}
                    }
                }
                Rectangle{visible:side.visible;Layout.preferredWidth:1;Layout.fillHeight:true;color:CalendarStyle.line;opacity:0.6}
                ColumnLayout {
                    id:main;Layout.fillWidth:true;Layout.fillHeight:true;spacing:0
                    Item {
                        Layout.fillWidth:true;Layout.preferredHeight:44
                        RowLayout {
                            anchors.left:parent.left;anchors.verticalCenter:parent.verticalCenter;anchors.leftMargin:12;spacing:7
                            CalendarButton{visible:!side.visible;symbol:"sidebar.left";text:"Calendarios";glass:true;onClicked:window.width<780?calendarListMenu.popup():app.sidebar=true}
                            CalendarButton{symbol:"plus";vector:true;text:"Crear evento";glass:true;onClicked:app.newAt(app.selectedDate)}
                        }
                        Rectangle {
                            anchors.centerIn:parent;width:viewSwitch.implicitWidth+8;height:34;radius:17;color:CalendarStyle.hover;border.width:1;border.color:CalendarStyle.line
                            Row {
                                id:viewSwitch;anchors.centerIn:parent
                                Repeater {
                                    model:[{id:"day",name:"Día"},{id:"week",name:"Semana"},{id:"month",name:"Mes"},{id:"year",name:"Año"}]
                                    delegate:AbstractButton{required property var modelData;implicitWidth:66;implicitHeight:28;hoverEnabled:true;Accessible.name:modelData.name;background:Rectangle{radius:14;color:app.view===parent.modelData.id?CalendarStyle.dark?"#5a5a5c":"#ffffff":parent.hovered?CalendarStyle.selection:"transparent"}contentItem:Text{text:parent.modelData.name;horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:12}onClicked:app.setView(modelData.id)}
                                }
                            }
                        }
                        RowLayout {
                            anchors.right:parent.right;anchors.rightMargin:12;anchors.verticalCenter:parent.verticalCenter
                            CalendarButton{symbol:"magnifyingglass";text:"Buscar eventos";glass:true;selected:app.searchOpen;onClicked:{app.searchOpen=!app.searchOpen;if(app.searchOpen)search.forceActiveFocus();else app.query="";}}
                        }
                    }
                    RowLayout {
                        Layout.fillWidth:true;Layout.preferredHeight:49;Layout.leftMargin:12;Layout.rightMargin:14;spacing:3
                        Text{Layout.fillWidth:true;text:app.view==="month"||app.view==="week"?"<b>"+app.focusDate.toLocaleDateString(app.locale,"MMMM")+"</b> "+app.focusDate.getFullYear():Dates.title(app.focusDate,app.view,app.locale);textFormat:Text.RichText;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:app.view==="day"?24:30;font.weight:Font.Normal;elide:Text.ElideRight}
                        CalendarButton{symbol:"chevron.left";vector:true;text:"Anterior";glass:true;implicitWidth:26;implicitHeight:26;onClicked:app.navigate(-1)}
                        CalendarButton{caption:"Hoy";text:"Ir a hoy";glass:true;implicitHeight:26;onClicked:app.go(new Date())}
                        CalendarButton{symbol:"chevron.right";vector:true;text:"Siguiente";glass:true;implicitWidth:26;implicitHeight:26;onClicked:app.navigate(1)}
                    }
                    Item {
                        id:views;Layout.fillWidth:true;Layout.fillHeight:true;clip:true
                        Column {
                            anchors.fill:parent;visible:app.view==="month"
                            Row{width:parent.width;height:27;Repeater{model:7;Text{required property int index;width:views.width/7;height:27;text:["Dom","Lun","Mar","Mié","Jue","Vie","Sáb"][(index+app.firstDay)%7];horizontalAlignment:Text.AlignRight;rightPadding:12;verticalAlignment:Text.AlignVCenter;color:CalendarStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12}}}
                            Item {
                                id:monthPane;width:parent.width;height:parent.height-27
                            Grid {
                                id:monthGrid;columns:7;width:parent.width;height:parent.height
                                readonly property int rowsCount:Dates.rows(app.focusDate,app.firstDay)
                                Repeater {
                                    model:Dates.cells(app.focusDate,app.firstDay).slice(0,monthGrid.rowsCount*7)
                                    delegate:Item {
                                        id:cell;required property var modelData;required property int index
                                        width:monthGrid.width/7;height:monthGrid.height/monthGrid.rowsCount
                                        readonly property bool today:Dates.same(modelData,app.now)
                                        readonly property bool selected:Dates.same(modelData,app.selectedDate)
                                        readonly property var entries:app.eventsFor(modelData).filter(e=>!Dates.isBand(e))
                                        readonly property int bands:Math.min(app.bandLayout.counts[Math.floor(index/7)]||0,Math.max(1,Math.floor((height-34)/20)))
                                        readonly property int maxRows:{const space=height-34-bands*20,n=Math.max(0,Math.floor(space/20));return entries.length>n?Math.max(0,Math.floor((space-12)/20)):n;}
                                        Rectangle{anchors.fill:parent;color:cell.selected?CalendarStyle.dark?"#28282a":"#f6f6f6":[0,6].includes(cell.modelData.getDay())?CalendarStyle.dark?"#222222":"#fafafa":CalendarStyle.canvas}
                                        Rectangle{width:parent.width;height:1;color:CalendarStyle.line;opacity:0.65}
                                        Rectangle{anchors.right:parent.right;width:1;height:parent.height;color:CalendarStyle.line;opacity:0.45}
                                        MouseArea{anchors.fill:parent;onClicked:app.selectedDate=cell.modelData;onDoubleClicked:app.newAt(cell.modelData,undefined,cell)}
                                        Rectangle{anchors.top:parent.top;anchors.right:parent.right;anchors.topMargin:4;anchors.rightMargin:8;width:24;height:24;radius:12;color:cell.today?CalendarStyle.accent:"transparent";Text{anchors.centerIn:parent;text:cell.modelData.getDate();color:cell.today?"white":cell.modelData.getMonth()===app.focusDate.getMonth()?CalendarStyle.text:CalendarStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:14}}
                                        Column {
                                            y:32+cell.bands*20;x:4;width:parent.width-8;spacing:2
                                            Repeater {
                                                model:cell.entries.slice(0,cell.maxRows)
                                                delegate:AbstractButton {
                                                    id:entry;required property var modelData
                                                    width:parent.width;height:18;hoverEnabled:true;Accessible.name:modelData.title
                                                    background:Rectangle{radius:4;color:entry.modelData.all_day?Qt.alpha(app.cal(entry.modelData.calendar_id).color,CalendarStyle.dark?0.38:0.22):entry.hovered?CalendarStyle.hover:"transparent"}
                                                    contentItem:RowLayout{spacing:4;Rectangle{width:5;height:5;radius:3;color:app.cal(entry.modelData.calendar_id).color;visible:!entry.modelData.all_day}Text{Layout.fillWidth:true;text:entry.modelData.title;color:entry.modelData.all_day?CalendarStyle.dark?"#eeeeee":Qt.darker(app.cal(entry.modelData.calendar_id).color,1.5):CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:11;elide:Text.ElideRight}Text{visible:!entry.modelData.all_day;text:Dates.time(entry.modelData.occurrence);color:CalendarStyle.secondary;font.pixelSize:10}}
                                                    onClicked:app.openEvent(modelData,entry)
                                                }
                                            }
                                            Text{visible:cell.entries.length>cell.maxRows;text:"+"+(cell.entries.length-cell.maxRows)+" más";color:CalendarStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:10;MouseArea{anchors.fill:parent;onClicked:{app.go(cell.modelData);app.setView("day");}}}
                                        }
                                    }
                                }
                            }
                            Repeater {
                                model:app.bandLayout.bars
                                delegate:AbstractButton {
                                    id:monthBand
                                    required property var modelData
                                    readonly property real rowHeight:monthGrid.height/monthGrid.rowsCount
                                    readonly property int availableLanes:Math.max(1,Math.floor((rowHeight-34)/20))
                                    visible:modelData.lane<availableLanes
                                    x:modelData.start*monthGrid.width/7+3
                                    y:modelData.week*rowHeight+32+modelData.lane*20
                                    width:modelData.span*monthGrid.width/7-6;height:18
                                    leftPadding:5;rightPadding:5;hoverEnabled:true;Accessible.name:modelData.event.title
                                    background:Rectangle{radius:3;color:Qt.alpha(app.cal(monthBand.modelData.event.calendar_id).color,CalendarStyle.dark?0.4:0.23);border.width:monthBand.hovered?1:0;border.color:app.cal(monthBand.modelData.event.calendar_id).color}
                                    contentItem:Text{text:monthBand.modelData.event.title;elide:Text.ElideRight;verticalAlignment:Text.AlignVCenter;color:CalendarStyle.dark?"#eeeeee":Qt.darker(app.cal(monthBand.modelData.event.calendar_id).color,1.5);font.family:Theme.fontFamily;font.pixelSize:11}
                                    onClicked:app.openEvent(modelData.event,monthBand)
                                }
                            }
                            }
                        }
                        ScrollView {
                            anchors.fill:parent;visible:app.view==="year";clip:true
                            Grid {
                                id:yearGrid;width:views.width;columns:views.width>850?4:3;spacing:28;padding:24
                                Repeater {
                                    model:12
                                    delegate:MiniMonth{required property int index;width:(yearGrid.width-48-28*(yearGrid.columns-1))/yearGrid.columns;month:new Date(app.focusDate.getFullYear(),index,1,12);selectedDate:app.selectedDate;firstDay:app.firstDay;redTitle:true;dayHeight:19;textSize:11;onPicked:d=>{app.go(d);app.setView("month");}}
                                }
                            }
                        }
                        ColumnLayout {
                            anchors.fill:parent;visible:app.view==="week"||app.view==="day";spacing:0
                            readonly property int count:app.view==="week"?7:1
                            id:timeView
                            Row {
                                Layout.fillWidth:true;Layout.preferredHeight:31;leftPadding:51
                                Repeater{model:timeView.count;Rectangle{
                                    required property int index;width:(views.width-51)/timeView.count;height:31;color:CalendarStyle.canvas
                                    readonly property date date:Dates.add(app.rangeStart,index)
                                    Row{anchors.centerIn:parent;spacing:4
                                        Text{text:parent.parent.date.toLocaleDateString(app.locale,"ddd");anchors.verticalCenter:parent.verticalCenter;color:CalendarStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12}
                                        Rectangle{width:23;height:23;radius:12;color:Dates.same(parent.parent.date,app.now)?CalendarStyle.accent:"transparent";Text{anchors.centerIn:parent;text:parent.parent.parent.date.getDate();color:Dates.same(parent.parent.parent.date,app.now)?"white":CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:13}}
                                    }
                                }}
                            }
                            Item {
                                id:allDayGrid
                                Layout.fillWidth:true;Layout.preferredHeight:barHeight
                                readonly property var bands:Dates.monthBands(app.visibleInstances.filter(e=>e.all_day),app.rangeStart,1)
                                readonly property real barHeight:Math.min(82,Math.max(26,(bands.counts[0]||0)*20+4))
                                clip:true
                                Text{x:2;width:46;text:"todo el día";color:CalendarStyle.secondary;font.pixelSize:9;horizontalAlignment:Text.AlignRight}
                                Repeater{
                                    model:allDayGrid.bands.bars
                                    delegate:AbstractButton{
                                        id:allEntry;required property var modelData
                                        x:51+(views.width-51)*modelData.start/timeView.count+2
                                        width:(views.width-51)*Math.min(modelData.span,timeView.count-modelData.start)/timeView.count-4
                                        y:modelData.lane*20+2;height:18;visible:modelData.start<timeView.count
                                        Accessible.name:modelData.event.title;leftPadding:5;rightPadding:5
                                        background:Rectangle{radius:3;color:Qt.alpha(app.cal(allEntry.modelData.event.calendar_id).color,CalendarStyle.dark?0.35:0.22)}
                                        contentItem:Text{text:allEntry.modelData.event.title;elide:Text.ElideRight;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:11;verticalAlignment:Text.AlignVCenter}
                                        onClicked:app.openEvent(modelData.event,allEntry)
                                    }
                                }
                            }
                            Flickable {
                                id:timeline;Layout.fillWidth:true;Layout.fillHeight:true;clip:true
                                contentWidth:width;contentHeight:24*app.hourHeight+20
                                Component.onCompleted:contentY=8*app.hourHeight
                                ScrollBar.vertical:ScrollBar{policy:ScrollBar.AsNeeded}
                                Row {
                                    x:51;width:timeline.width-51;height:24*app.hourHeight
                                    Repeater{model:timeView.count;Rectangle{required property int index;width:(timeline.width-51)/timeView.count;height:24*app.hourHeight;color:[0,6].includes(Dates.add(app.rangeStart,index).getDay())?(CalendarStyle.dark?"#222222":"#f8f8f8"):"transparent"}}
                                }
                                Rectangle{
                                    z:5;visible:app.todayInRange
                                    x:51;y:(app.now.getHours()+app.now.getMinutes()/60)*app.hourHeight;width:timeline.width-51;height:1;color:Qt.alpha(CalendarStyle.accent,0.25)
                                    Rectangle{x:-50;y:-8;width:49;height:17;radius:7;color:CalendarStyle.accent;Text{anchors.centerIn:parent;text:Dates.clock(app.now.getHours(),app.now.getMinutes());font.pixelSize:10;font.family:Theme.fontFamily;color:"white"}}
                                }
                                Repeater {
                                    model:25
                                    delegate:Item{required property int index;y:index*app.hourHeight;width:timeline.width;height:1;Text{x:0;y:-7;width:45;visible:!app.todayInRange||Math.abs(index-app.now.getHours()-app.now.getMinutes()/60)*app.hourHeight>=12;text:index===24?"":Dates.clock(index,0);horizontalAlignment:Text.AlignRight;color:CalendarStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:10}Rectangle{x:51;width:parent.width-51;height:1;color:CalendarStyle.line;opacity:0.55}}
                                }
                                Row {
                                    x:51;width:parent.width-51;height:24*app.hourHeight
                                    Repeater {
                                        model:timeView.count
                                        delegate:Item {
                                            id:dayColumn;required property int index;width:(timeline.width-51)/timeView.count;height:24*app.hourHeight
                                            readonly property date date:Dates.add(app.rangeStart,index)
                                            Rectangle{anchors.right:parent.right;width:1;height:parent.height;color:CalendarStyle.line;opacity:0.45}
                                            MouseArea{anchors.fill:parent;onDoubleClicked:m=>app.newAt(dayColumn.date,Math.min(23.75,Math.floor(m.y/(app.hourHeight/4))/4),dayColumn)}
                                            Repeater {
                                                model:app.blocks(dayColumn.date)
                                                delegate:AbstractButton {
                                                    id:timed;required property var modelData
                                                    x:2+(parent.width-5)*modelData.col/modelData.cols;y:modelData.y;width:(parent.width-5)/modelData.cols;height:modelData.h-1
                                                    hoverEnabled:true;Accessible.name:modelData.event.title
                                                    background:Rectangle{radius:3;color:Qt.alpha(app.cal(timed.modelData.event.calendar_id).color,CalendarStyle.dark?0.35:0.16);border.width:timed.hovered?1:0;border.color:app.cal(timed.modelData.event.calendar_id).color;Rectangle{x:1;y:2;width:2;height:parent.height-4;radius:1;color:app.cal(timed.modelData.event.calendar_id).color}}
                                                    contentItem:Column{spacing:2;Text{width:parent.width;text:timed.modelData.event.title;elide:Text.ElideRight;color:CalendarStyle.dark?"#eeeeee":Qt.darker(app.cal(timed.modelData.event.calendar_id).color,1.5);font.family:Theme.fontFamily;font.pixelSize:11;font.weight:Font.DemiBold}Text{visible:timed.height>38;width:parent.width;text:Dates.time(timed.modelData.event.occurrence)+"–"+Dates.time(timed.modelData.event.finish);elide:Text.ElideRight;color:CalendarStyle.secondary;font.pixelSize:10}}
                                                    leftPadding:5;topPadding:4;rightPadding:4
                                                    onClicked:app.openEvent(modelData.event,timed)
                                                }
                                            }
                                            Rectangle{visible:Dates.same(dayColumn.date,app.now);y:(app.now.getHours()+app.now.getMinutes()/60)*hourHeight;width:parent.width;height:1;color:CalendarStyle.accent;Rectangle{x:-3;y:-3;width:7;height:7;radius:4;color:CalendarStyle.accent}}
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
                Rectangle {
                    visible:app.searchOpen;Layout.preferredWidth:230;Layout.fillHeight:true;color:CalendarStyle.sidebar
                    ColumnLayout {
                        anchors.fill:parent;anchors.margins:12
                        CalendarField{id:search;Layout.fillWidth:true;placeholderText:"Buscar eventos";text:app.query;onTextEdited:app.query=text;selectByMouse:true;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:12;Keys.onEscapePressed:{app.searchOpen=false;app.query="";}}
                        ListView{Layout.fillWidth:true;Layout.fillHeight:true;clip:true;spacing:1;model:app.searchResults;delegate:AbstractButton{id:searchItem;required property var modelData;width:ListView.view.width;implicitHeight:64;hoverEnabled:true;Accessible.name:modelData.title;background:Rectangle{radius:7;color:searchItem.hovered?CalendarStyle.hover:"transparent"}contentItem:Column{spacing:5;Text{width:parent.width;text:searchItem.modelData.title;elide:Text.ElideRight;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:12;font.weight:Font.DemiBold}Text{text:Dates.displayDate(searchItem.modelData.start.substring(0,10))+"  "+Dates.time(searchItem.modelData.start);color:CalendarStyle.secondary;font.pixelSize:11}}onClicked:{app.go(Dates.date(modelData.start.substring(0,10)));app.openEvent(modelData,searchItem);}}}
                    }
                }
            }
            ShaderEffectSource{id:glassTexture;sourceItem:scene;hideSource:false;live:false;visible:false}
            Rectangle {
                anchors.left:parent.left;anchors.right:parent.right;anchors.bottom:parent.bottom;visible:app.error!=="";height:errorText.implicitHeight+20;color:CalendarStyle.toolbar;z:100
                Text{id:errorText;anchors.left:parent.left;anchors.right:parent.right;anchors.margins:12;anchors.verticalCenter:parent.verticalCenter;text:app.error;color:CalendarStyle.accent;font.family:Theme.fontFamily;font.pixelSize:12;wrapMode:Text.Wrap}
            }
            CalendarMenu{id:themeMenu;MenuItem{text:"Automático";checkable:true;checked:CalendarStyle.mode==="auto";onTriggered:CalendarStyle.setMode("auto")}MenuItem{text:"Claro";checkable:true;checked:CalendarStyle.mode==="light";onTriggered:CalendarStyle.setMode("light")}MenuItem{text:"Oscuro";checkable:true;checked:CalendarStyle.mode==="dark";onTriggered:CalendarStyle.setMode("dark")}}
            CalendarMenu{id:calendarListMenu;Repeater{model:app.calendars;MenuItem{required property var modelData;text:modelData.name;checkable:true;checked:!!modelData.visible;onTriggered:app.send({op:"toggle",id:modelData.id})}}MenuSeparator{}MenuItem{text:"Opciones…";onTriggered:settingsMenu.popup()}}
            CalendarMenu{id:settingsMenu;MenuItem{text:"Nuevo calendario…";onTriggered:app.calendarEdit(null)}MenuItem{text:"Semana empieza el domingo";checkable:true;checked:app.firstDay===0;onTriggered:CalendarStyle.setWeekStart(0)}MenuItem{text:"Semana empieza el lunes";checkable:true;checked:app.firstDay===1;onTriggered:CalendarStyle.setWeekStart(1)}MenuItem{text:"Apariencia…";onTriggered:themeMenu.popup()}MenuItem{text:"Buscar evento…";onTriggered:{app.searchOpen=true;search.forceActiveFocus();}}}
            Popup {
                id:eventPopup;popupType:Popup.Item;width:370;height:Math.min(implicitHeight,scene.height-74);padding:18;focus:true;closePolicy:saving?Popup.NoAutoClose:Popup.CloseOnEscape|Popup.CloseOnPressOutside
                property string editId:""
                property bool repeating:false
                property bool datesExpanded:true
                property bool saving:false
                onOpened:saving=false
                background:CalendarGlass{sourceTexture:glassTexture;sourceSurface:scene;shaderPath:app.glassPath}
                contentItem:ScrollView {
                    implicitHeight:eventFields.implicitHeight;clip:true
                    ColumnLayout {
                        id:eventFields;width:eventPopup.availableWidth;spacing:12
                        RowLayout {
                            Layout.fillWidth:true;spacing:8
                            CalendarButton{symbol:"xmark";text:"Cerrar";implicitWidth:22;onClicked:eventPopup.close()}
                            Label{text:"Info";color:CalendarStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:13}
                            Item{Layout.fillWidth:true}
                        }
                        Rectangle {
                            Layout.fillWidth:true;implicitHeight:identityFields.implicitHeight+20;radius:13;color:CalendarStyle.dark?"#343434":"#f0f0f1"
                            ColumnLayout {
                                id:identityFields;anchors.fill:parent;anchors.margins:10;spacing:8
                                RowLayout {
                                    Layout.fillWidth:true
                                    CalendarField{id:titleInput;Layout.fillWidth:true;placeholderText:"Nuevo evento";font.family:Theme.fontFamily;font.pixelSize:18;font.weight:Font.DemiBold;color:CalendarStyle.text;selectByMouse:true;background:Item{}}
                                    CalendarCombo{id:calendarInput;Layout.preferredWidth:45;model:app.calendars;textRole:"name";implicitHeight:25;Accessible.name:"Calendario";contentItem:Item{Rectangle{anchors.centerIn:parent;width:12;height:12;radius:6;color:app.calendars[calendarInput.currentIndex]?app.calendars[calendarInput.currentIndex].color:"#3498db"}}}
                                }
                                Rectangle{Layout.fillWidth:true;height:1;color:CalendarStyle.line}
                                CalendarField{id:locationInput;Layout.fillWidth:true;placeholderText:"Añadir ubicación";font.family:Theme.fontFamily;font.pixelSize:13;color:CalendarStyle.text;selectByMouse:true;background:Item{}}
                            }
                        }
                        Rectangle {
                            Layout.fillWidth:true;implicitHeight:dateFields.implicitHeight+20;radius:13;color:CalendarStyle.dark?"#343434":"#f0f0f1"
                            ColumnLayout {
                                id:dateFields;anchors.fill:parent;anchors.margins:10;spacing:8
                                AbstractButton {
                                    id:dateSummary;Layout.fillWidth:true;implicitHeight:52;visible:!eventPopup.datesExpanded
                                    Accessible.name:"Editar fechas del evento";hoverEnabled:true
                                    background:Rectangle{radius:7;color:dateSummary.hovered?CalendarStyle.hover:"transparent"}
                                    contentItem:Column {
                                        spacing:9
                                        Text{width:parent.width;text:startDate.text+(allDay.checked?" · Todo el día":"  "+startTime.text+" – "+endTime.text)+(endDate.text!==startDate.text?" · "+endDate.text:"");elide:Text.ElideRight;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:13}
                                        Text{width:parent.width;text:repeatInput.currentIndex>0?repeatInput.currentText:"Sin repetición";elide:Text.ElideRight;color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:13}
                                    }
                                    onClicked:eventPopup.datesExpanded=true
                                }
                                CalendarCheck{id:allDay;visible:eventPopup.datesExpanded;text:"Todo el día";font.family:Theme.fontFamily;font.pixelSize:12;Layout.alignment:Qt.AlignHCenter}
                        GridLayout {
                            visible:eventPopup.datesExpanded
                            Layout.fillWidth:true;columns:3;rowSpacing:8;columnSpacing:6
                            Label{text:"Inicio";color:CalendarStyle.secondary;font.pixelSize:12}
                            CalendarDateField{id:startDate;Layout.fillWidth:true;placeholderText:"DD/MM/AAAA";font.pixelSize:12;selectByMouse:true;color:CalendarStyle.text}
                            CalendarField{id:startTime;visible:!allDay.checked;Layout.preferredWidth:82;placeholderText:"9:00 AM";font.pixelSize:12;selectByMouse:true;color:CalendarStyle.text}
                            Item{visible:allDay.checked;width:1;height:1}
                            Label{text:"Fin";color:CalendarStyle.secondary;font.pixelSize:12}
                            CalendarDateField{id:endDate;Layout.fillWidth:true;placeholderText:"DD/MM/AAAA";font.pixelSize:12;selectByMouse:true;color:CalendarStyle.text}
                            CalendarField{id:endTime;visible:!allDay.checked;Layout.preferredWidth:82;placeholderText:"10:00 AM";font.pixelSize:12;selectByMouse:true;color:CalendarStyle.text}
                            Item{visible:allDay.checked;width:1;height:1}
                            Label{text:"Repetir";color:CalendarStyle.secondary;font.pixelSize:12}
                            CalendarCombo{id:repeatInput;Layout.columnSpan:2;Layout.fillWidth:true;model:["Nunca","Cada día","Cada semana","Cada mes","Cada año"];font.family:Theme.fontFamily;font.pixelSize:12;implicitHeight:28}
                            Label{visible:repeatInput.currentIndex>0;text:"Hasta";color:CalendarStyle.secondary;font.pixelSize:12}
                            CalendarDateField{id:untilInput;visible:repeatInput.currentIndex>0;Layout.columnSpan:2;Layout.fillWidth:true;placeholderText:"Sin fecha final";font.pixelSize:12;color:CalendarStyle.text;selectByMouse:true}
                        }
                            }
                        }
                        Rectangle {
                            Layout.fillWidth:true;implicitHeight:80;radius:13;color:CalendarStyle.dark?"#343434":"#f0f0f1"
                            TextArea{id:notesInput;anchors.fill:parent;anchors.margins:7;placeholderText:"Añadir nota";placeholderTextColor:CalendarStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:13;color:CalendarStyle.text;wrapMode:TextEdit.Wrap;selectByMouse:true;background:Item{}}
                        }
                        Label{visible:eventPopup.repeating;Layout.fillWidth:true;text:"Los cambios se aplican a toda la serie.";wrapMode:Text.Wrap;color:CalendarStyle.secondary;font.pixelSize:10}
                        Label{visible:app.error!=="";Layout.fillWidth:true;text:app.error;wrapMode:Text.Wrap;color:CalendarStyle.accent;font.pixelSize:11}
                        RowLayout {
                            Layout.fillWidth:true
                            CalendarButton{visible:eventPopup.editId!=="";caption:"Eliminar";text:"Eliminar evento";ink:CalendarStyle.accent;enabled:!eventPopup.saving;onClicked:deleteEvent.open()}
                            Item{Layout.fillWidth:true}
                            CalendarButton{caption:"Cancelar";text:"Cancelar cambios";enabled:!eventPopup.saving;onClicked:eventPopup.close()}
                            CalendarButton{id:saveButton;caption:eventPopup.saving?"Guardando…":"Listo";text:"Guardar evento";ink:CalendarStyle.accent;glass:true;enabled:!eventPopup.saving;onClicked:app.saveEvent()}
                        }
                    }
                }
            }
            Popup {
                id:calendarPopup;popupType:Popup.Item;anchors.centerIn:parent;width:300;padding:18;modal:true;focus:true
                property string editId:""
                property color color:"#3498db"
                background:Rectangle{radius:15;color:CalendarStyle.toolbar;border.color:CalendarStyle.line}
                ColumnLayout {
                    width:parent.width;spacing:14
                    Label{text:calendarPopup.editId?"Editar calendario":"Nuevo calendario";color:CalendarStyle.text;font.family:Theme.fontFamily;font.pixelSize:17;font.weight:Font.DemiBold}
                    CalendarField{id:calendarName;Layout.fillWidth:true;placeholderText:"Nombre";color:CalendarStyle.text;selectByMouse:true}
                    Row {
                        spacing:10
                        Repeater{model:["#ff453a","#ff9f0a","#ffd60a","#32d74b","#3498db","#a55eea","#a2a2a7"];delegate:AbstractButton{required property string modelData;implicitWidth:24;implicitHeight:24;Accessible.name:"Color "+modelData;background:Rectangle{radius:12;color:parent.modelData;border.width:calendarPopup.color==parent.modelData?2:0;border.color:CalendarStyle.text}onClicked:calendarPopup.color=modelData}}
                    }
                    Label{visible:app.error!=="";Layout.fillWidth:true;text:app.error;wrapMode:Text.Wrap;color:CalendarStyle.accent;font.pixelSize:11}
                    RowLayout{Layout.fillWidth:true;CalendarButton{visible:calendarPopup.editId!=="";caption:"Quitar";text:"Quitar calendario vacío";onClicked:app.send({op:"delete-calendar",id:calendarPopup.editId})}Item{Layout.fillWidth:true}CalendarButton{caption:"Cancelar";text:"Cancelar";onClicked:calendarPopup.close()}CalendarButton{caption:"Listo";text:"Guardar calendario";ink:CalendarStyle.accent;onClicked:app.send({op:"calendar",id:calendarPopup.editId,name:calendarName.text,color:String(calendarPopup.color)})}}
                }
            }
            Dialog {
                id:deleteEvent;popupType:Popup.Item;anchors.centerIn:parent;modal:true;title:eventPopup.repeating?"¿Eliminar toda la serie?":"¿Eliminar este evento?";standardButtons:Dialog.Yes|Dialog.Cancel
                background:Rectangle{radius:15;color:CalendarStyle.toolbar;border.color:CalendarStyle.line}
                onAccepted:app.send({op:"delete",id:eventPopup.editId})
            }
        }
    }
}
