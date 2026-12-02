//@ pragma UseQApplication
//@ pragma AppId com.ishell.voicememos
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Dialogs
import QtMultimedia
import Quickshell
import Quickshell.Io
import "apps/voice-memos"

ShellRoot {
    id:app
    property var memos:[]
    property string selected:""
    property string folder:"all"
    property string query:""
    property bool sidebar:true
    property bool ready:false
    property bool recording:false
    property bool paused:false
    property bool trimming:false
    property bool closing:false
    property real recordDuration:0
    property var livePeaks:[]
    property string error:""
    property string message:""
    property var pending:({})
    property int serial:0
    readonly property bool busy:Object.keys(pending).length>0
    readonly property var current:memos.find(m=>m.id===selected)||null
    readonly property var shown:memos.filter(m=>(folder==="deleted"?m.deleted:!m.deleted&&(folder!=="favorites"||m.favorite))&&(!query||m.title.toLocaleLowerCase().includes(query.toLocaleLowerCase())))
    readonly property real audioDuration:recording?recordDuration:current?current.duration:0
    readonly property var waveform:recording?livePeaks:current?current.peaks:[]
    readonly property real position:recording?recordDuration:player.position/1000
    function clock(seconds,precise){const value=Math.max(0,seconds);return (precise?String(Math.floor(value/60)).padStart(2,"0"):Math.floor(value/60))+":"+String(Math.floor(value%60)).padStart(2,"0")+(precise?"."+String(Math.floor(value%1*100)).padStart(2,"0"):"");}
    function dateLabel(epoch){return new Date(epoch*1000).toLocaleDateString(Qt.locale("es_CR"),"d MMM yyyy");}
    function send(r){if(!store.running){error="El guardado se detuvo. Conserva esta ventana abierta.";return;}r.request=++serial;pending=Object.assign({},pending,{[String(r.request)]:r});store.write(JSON.stringify(r)+"\n");}
    function pick(id){if(recording)return;player.stop();selected=id;trimming=false;player.source=current?current.url:"";}
    function receive(r){
        if(r.event==="level"){recordDuration=r.duration;livePeaks=livePeaks.concat([r.peak]);return;}
        if(r.event==="capture-ended"){if(r.error)error=r.error;send({op:"stop"});return;}
        const left=Object.assign({},pending);delete left[String(r.request)];pending=left;
        if(!r.ok){if((r.op==="trim"||r.op==="revert")&&current)player.source=current.url;error=r.error||"No se pudo guardar.";if(r.op==="stop"){recording=false;paused=false;}if(closing){closing=false;window.visible=true;}return;}
        error="";
        if(r.memos){memos=r.memos;ready=true;}
        if(r.op==="record"){recording=true;paused=false;recordDuration=0;livePeaks=[];trimming=false;}
        if(r.op==="pause")paused=r.paused;
        if(r.op==="stop"){recording=false;paused=false;folder="all";query="";search.text="";pick(r.selected);}
        if(r.op==="trim"||r.op==="revert"){player.source="";player.source=current?current.url:"";trimming=false;}
        if(r.op==="export")message="Grabación exportada";
        if(!recording&&(!current||!shown.some(m=>m.id===selected)))pick(shown.length?shown[0].id:"");
        if(closing&&!busy&&!recording)Qt.quit();
    }
    function record(){if(busy||recording)return;player.stop();message="";send({op:"record"});}
    function playback(){if(!current||recording)return;if(player.playbackState===MediaPlayer.PlayingState)player.pause();else player.play();}
    function seek(seconds){if(!recording&&current)player.setPosition(Math.round(Math.max(0,Math.min(audioDuration,seconds))*1000));}
    function beginTrim(){player.pause();trimming=true;trimRange.first.value=0;trimRange.second.value=audioDuration;}
    function trim(remove){player.stop();player.source="";send({op:"trim",id:selected,start:trimRange.first.value,end:trimRange.second.value,remove:remove});}
    IpcHandler {
        target: "voicememos"
        function show(): void { window.visible = true; scene.forceActiveFocus(); }
        function pauseRecording(): void { if (app.recording && !app.busy) app.send({op:"pause"}); }
        function stopRecording(): void { if (app.recording && !app.busy) app.send({op:"stop"}); }
    }
    Process {
        id:store;command:["python3",Quickshell.shellPath("scripts/voice-memos-store.py")];stdinEnabled:true;running:true
        onStarted:app.send({op:"list"})
        stdout:SplitParser{onRead:data=>{try{app.receive(JSON.parse(data));}catch(e){app.error="No se pudo leer la biblioteca de audio.";}}}
        onExited:{if(!app.closing)app.error="El guardado se detuvo. Vuelve a abrir Voice Memos antes de grabar.";}
    }
    MediaPlayer {
        id:player;audioOutput:AudioOutput{volume:Quickshell.env("ISHELL_VOICE_MUTE")==="1"?0:1}
        playbackRate:speed.value
        onErrorOccurred:(code,text)=>app.error=text
    }
    FloatingWindow {
        id:window;title:"Voice Memos";implicitWidth:1000;implicitHeight:680;minimumSize:Qt.size(680,500);visible:true;color:VoiceStyle.canvas
        onClosed:{if(app.recording){app.closing=true;app.send({op:"stop"});}else if(app.busy)app.closing=true;else Qt.quit();}
        Control {
            id:scene;anchors.fill:parent;font.family:Theme.fontFamily;font.pixelSize:13
            background:Rectangle{color:VoiceStyle.canvas}
            palette.text:VoiceStyle.text;palette.windowText:VoiceStyle.text;palette.buttonText:VoiceStyle.text;palette.base:VoiceStyle.canvas;palette.window:VoiceStyle.canvas;palette.button:VoiceStyle.capsule;palette.highlight:VoiceStyle.accent
            Shortcut{sequence:"Space";enabled:!rename.activeFocus&&!search.activeFocus;onActivated:app.playback()}
            Shortcut{sequence:"Ctrl+N";onActivated:app.record()}
            Shortcut{sequence:"Ctrl+F";onActivated:search.forceActiveFocus()}
            RowLayout {
                anchors.fill:parent;spacing:0
                Rectangle {
                    visible:app.sidebar;Layout.preferredWidth:264;Layout.fillHeight:true;color:VoiceStyle.sidebar
                    ColumnLayout {
                        anchors.fill:parent;spacing:0
                        RowLayout{Layout.fillWidth:true;Layout.preferredHeight:38;Layout.maximumHeight:38;Layout.minimumHeight:38;Layout.leftMargin:10;Layout.rightMargin:10;VoiceButton{symbol:"sidebar.left";text:"Ocultar barra lateral";onClicked:app.sidebar=false}Item{Layout.fillWidth:true}VoiceButton{symbol:"ellipsis.circle";text:"Opciones";onClicked:options.popup()}}
                        VoiceButton{Layout.fillWidth:true;enabled:!app.recording;caption:app.folder==="deleted"?"Eliminadas recientemente":app.folder==="favorites"?"Favoritas":"Todas las grabaciones";text:"Seleccionar carpeta";onClicked:folders.popup()}
                        VoiceField{id:search;Layout.fillWidth:true;Layout.margins:12;placeholderText:"Buscar grabaciones";enabled:!app.recording;onTextEdited:app.query=text}
                        ListView {
                            id:library;Layout.fillWidth:true;Layout.fillHeight:true;clip:true;model:app.shown;enabled:!app.recording
                            delegate:AbstractButton {
                                id:memoRow;required property var modelData;width:ListView.view.width;implicitHeight:52;hoverEnabled:true;Accessible.name:modelData.title
                                background:Rectangle{color:app.selected===memoRow.modelData.id?VoiceStyle.accent:memoRow.hovered?VoiceStyle.hover:"transparent"}
                                contentItem:Column {
                                    anchors.fill:parent;anchors.margins:12;spacing:4
                                    Text{width:parent.width;text:memoRow.modelData.title;font.family:Theme.fontFamily;font.pixelSize:13;font.weight:Font.DemiBold;color:app.selected===memoRow.modelData.id?"white":VoiceStyle.text;elide:Text.ElideRight}
                                    Row{width:parent.width;Text{width:parent.width-45;text:app.dateLabel(memoRow.modelData.created);font.family:Theme.fontFamily;font.pixelSize:11;color:app.selected===memoRow.modelData.id?"#ddffffff":VoiceStyle.secondary}Text{width:45;text:app.clock(memoRow.modelData.duration,false);horizontalAlignment:Text.AlignRight;font.family:Theme.fontFamily;font.pixelSize:11;color:app.selected===memoRow.modelData.id?"#ddffffff":VoiceStyle.secondary}}
                                }
                                onClicked:app.pick(modelData.id)
                            }
                        }
                        Rectangle {
                            Layout.fillWidth:true;Layout.preferredHeight:76;color:VoiceStyle.hover
                            AbstractButton {
                                id:recordButton;anchors.centerIn:parent;implicitWidth:48;implicitHeight:48;enabled:app.ready&&!app.recording&&!app.busy;Accessible.name:"Iniciar grabación"
                                background:Rectangle{radius:24;color:"transparent";border.width:2;border.color:recordButton.activeFocus?VoiceStyle.accent:VoiceStyle.secondary}
                                contentItem:Rectangle{anchors.fill:parent;anchors.margins:5;radius:width/2;color:recordButton.down?"#b82a22":"#ff453a";opacity:recordButton.enabled?1:0.4}
                                onClicked:app.record()
                            }
                        }
                    }
                }
                ColumnLayout {
                    Layout.fillWidth:true;Layout.fillHeight:true;spacing:0
                    RowLayout {
                        Layout.fillWidth:true;Layout.preferredHeight:38;Layout.maximumHeight:38;Layout.minimumHeight:38;Layout.leftMargin:10;Layout.rightMargin:10;spacing:2
                        VoiceButton{visible:!app.sidebar;symbol:"sidebar.left";text:"Mostrar barra lateral";onClicked:app.sidebar=true}
                        TextField {
                            id:rename;Layout.fillWidth:true;text:app.recording?"Nueva grabación":app.current?app.current.title:"Voice Memos";readOnly:app.recording||!app.current;horizontalAlignment:Text.AlignHCenter;selectByMouse:true;padding:0;font.family:Theme.fontFamily;font.pixelSize:13;color:VoiceStyle.text;background:Item{}
                            onEditingFinished:if(app.current&&!app.recording&&text.trim()&&text!==app.current.title)app.send({op:"rename",id:app.selected,title:text})
                        }
                        VoiceButton{symbol:"square.and.arrow.up";text:"Exportar audio";enabled:!!app.current&&!app.recording&&!app.busy;onClicked:exportDialog.open()}
                        VoiceButton{id:favoriteButton;symbol:app.current&&app.current.favorite?"heart.fill":"heart";text:"Favorita";enabled:!!app.current&&!app.recording;onClicked:app.send({op:"favorite",id:app.selected})}
                        VoiceButton{id:deleteButton;symbol:"trash";text:app.folder==="deleted"?"Restaurar grabación":"Eliminar grabación";enabled:!!app.current&&!app.recording;onClicked:{player.stop();app.send({op:app.folder==="deleted"?"restore":"delete",id:app.selected});}}
                        VoiceButton{symbol:"slider.horizontal.3";text:"Opciones de reproducción";enabled:!!app.current&&!app.recording;onClicked:playOptions.open()}
                        VoiceButton{caption:app.trimming?"Cancelar":"Editar";text:"Editar grabación";enabled:!!app.current&&!app.recording&&!app.busy;onClicked:{if(app.trimming)app.trimming=false;else app.beginTrim();}}
                    }
                    Rectangle{Layout.fillWidth:true;height:1;color:VoiceStyle.line}
                    Item{Layout.fillWidth:true;Layout.preferredHeight:28}
                    Rectangle {
                        Layout.fillWidth:true;Layout.fillHeight:true;Layout.minimumHeight:170;Layout.maximumHeight:300;color:VoiceStyle.dark?"#252527":"#f4f4f6"
                        Waveform{id:mainWave;anchors.fill:parent;peaks:app.waveform;duration:app.audioDuration;position:app.position;recording:app.recording;trimming:app.trimming;trimStart:trimRange.first.value;trimEnd:trimRange.second.value;onSeek:seconds=>app.seek(seconds)}
                        Text{anchors.centerIn:parent;visible:!app.current&&!app.recording;text:"Sin grabaciones";font.family:Theme.fontFamily;font.pixelSize:22;font.weight:Font.DemiBold;color:VoiceStyle.secondary}
                    }
                    Item{Layout.fillHeight:true;Layout.minimumHeight:20;Layout.maximumHeight:56}
                    ColumnLayout {
                        Layout.fillWidth:true;Layout.leftMargin:30;Layout.rightMargin:30;spacing:5
                        Rectangle {
                            Layout.fillWidth:true;Layout.preferredHeight:46;radius:5;color:VoiceStyle.hover
                            Waveform{anchors.fill:parent;anchors.margins:3;overview:true;peaks:app.waveform;duration:app.audioDuration;position:app.position;recording:app.recording;trimming:app.trimming;trimStart:trimRange.first.value;trimEnd:trimRange.second.value;onSeek:seconds=>app.seek(seconds)}
                        }
                        RowLayout{Layout.fillWidth:true;Text{text:"0:00";color:VoiceStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:11}Item{Layout.fillWidth:true}Text{text:app.clock(app.audioDuration,false);color:VoiceStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:11}}
                        RangeSlider {
                            id:trimRange;visible:app.trimming;Layout.fillWidth:true;from:0;to:app.audioDuration;first.value:0;second.value:app.audioDuration
                            background:Rectangle{x:trimRange.leftPadding;y:trimRange.topPadding+trimRange.availableHeight/2-2;width:trimRange.availableWidth;height:4;radius:2;color:VoiceStyle.line;Rectangle{x:trimRange.first.visualPosition*parent.width;width:(trimRange.second.visualPosition-trimRange.first.visualPosition)*parent.width;height:parent.height;color:"#ffd60a"}}
                            first.handle:Rectangle{x:trimRange.leftPadding+trimRange.first.visualPosition*trimRange.availableWidth-width/2;y:trimRange.topPadding+trimRange.availableHeight/2-height/2;width:10;height:26;radius:3;color:"#ffd60a"}
                            second.handle:Rectangle{x:trimRange.leftPadding+trimRange.second.visualPosition*trimRange.availableWidth-width/2;y:trimRange.topPadding+trimRange.availableHeight/2-height/2;width:10;height:26;radius:3;color:"#ffd60a"}
                        }
                    }
                    Text{Layout.alignment:Qt.AlignHCenter;Layout.topMargin:16;text:app.clock(app.position,true);font.family:Theme.fontFamily;font.pixelSize:30;font.weight:Font.DemiBold;color:VoiceStyle.text}
                    Text{visible:app.recording;Layout.alignment:Qt.AlignHCenter;text:app.paused?"En pausa":"Grabando";font.family:Theme.fontFamily;font.pixelSize:12;color:"#ff453a"}
                    Item{Layout.fillHeight:true;Layout.minimumHeight:15;Layout.maximumHeight:40}
                    RowLayout {
                        Layout.fillWidth:true;Layout.leftMargin:22;Layout.rightMargin:22;Layout.bottomMargin:18;spacing:16
                        VoiceButton{id:trimButton;visible:app.trimming;caption:"Recortar";text:"Conservar selección";ink:"#d49b00";enabled:!app.busy;onClicked:app.trim(false)}
                        VoiceButton{visible:app.trimming;caption:"Eliminar";text:"Eliminar selección";ink:"#d49b00";enabled:!app.busy;onClicked:app.trim(true)}
                        Item{Layout.fillWidth:true}
                        VoiceButton{visible:!app.recording;symbol:"gobackward.15";iconSize:24;text:"Retroceder 15 segundos";enabled:!!app.current;onClicked:app.seek(app.position-15)}
                        VoiceButton{id:playButton;iconSize:28;visible:!app.recording;symbol:player.playbackState===MediaPlayer.PlayingState?"pause.fill":"play.fill";text:player.playbackState===MediaPlayer.PlayingState?"Pausar":"Reproducir";implicitWidth:46;implicitHeight:46;enabled:!!app.current&&!app.busy;onClicked:app.playback()}
                        VoiceButton{visible:!app.recording;symbol:"goforward.15";iconSize:24;text:"Avanzar 15 segundos";enabled:!!app.current;onClicked:app.seek(app.position+15)}
                        VoiceButton{visible:app.recording;symbol:app.paused?"play.fill":"pause.fill";text:app.paused?"Reanudar grabación":"Pausar grabación";ink:"#ff453a";enabled:!app.busy;onClicked:app.send({op:"pause"})}
                        Item{Layout.fillWidth:true}
                        VoiceButton{visible:app.recording;caption:"Listo";text:"Terminar y guardar grabación";ink:VoiceStyle.accent;enabled:!app.busy;onClicked:app.send({op:"stop"})}
                        VoiceButton{visible:app.trimming;caption:"Cancelar";text:"Cancelar recorte";enabled:!app.busy;onClicked:app.trimming=false}
                    }
                    Text{visible:app.error!==""||app.message!=="";Layout.fillWidth:true;Layout.margins:12;text:app.error||app.message;wrapMode:Text.Wrap;font.family:Theme.fontFamily;font.pixelSize:12;color:app.error?"#ff453a":VoiceStyle.secondary}
                }
            }
            VoiceMenu{id:folders;MenuItem{text:"Todas las grabaciones";onTriggered:{app.folder="all";app.pick(app.shown.length?app.shown[0].id:"");}}MenuItem{text:"Favoritas";onTriggered:{app.folder="favorites";app.pick(app.shown.length?app.shown[0].id:"");}}MenuItem{text:"Eliminadas recientemente";onTriggered:{app.folder="deleted";app.pick(app.shown.length?app.shown[0].id:"");}}}
            VoiceMenu{id:options;MenuItem{text:"Automático";checkable:true;checked:VoiceStyle.mode==="auto";onTriggered:VoiceStyle.setMode("auto")}MenuItem{text:"Claro";checkable:true;checked:VoiceStyle.mode==="light";onTriggered:VoiceStyle.setMode("light")}MenuItem{text:"Oscuro";checkable:true;checked:VoiceStyle.mode==="dark";onTriggered:VoiceStyle.setMode("dark")}MenuSeparator{}MenuItem{text:"Restaurar audio original";enabled:!!app.current&&!app.recording&&!app.busy;onTriggered:{player.stop();player.source="";app.send({op:"revert",id:app.selected});}}}
            Popup {
                id:playOptions;popupType:Popup.Item;x:scene.width-width-20;y:42;width:250;padding:16
                background:Rectangle{radius:15;color:VoiceStyle.toolbar;border.color:VoiceStyle.line}
                ColumnLayout{width:parent.width;spacing:10;Text{text:"Velocidad de reproducción";color:VoiceStyle.text;font.family:Theme.fontFamily;font.pixelSize:13}Slider{id:speed;Layout.fillWidth:true;from:0.5;to:2;stepSize:0.25;value:1}Text{Layout.alignment:Qt.AlignHCenter;text:speed.value+"×";color:VoiceStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12}}
            }
            FileDialog{id:exportDialog;title:"Exportar grabación";fileMode:FileDialog.SaveFile;nameFilters:["Audio WAV (*.wav)","Audio M4A (*.m4a)"];defaultSuffix:"wav";onAccepted:app.send({op:"export",id:app.selected,url:String(selectedFile)})}
        }
    }
}
