import QtQuick
import "../../"
Item {
    id:wave
    property var peaks:[]
    property real duration:0
    property real position:0
    property bool overview:false
    property bool recording:false
    property bool trimming:false
    property real trimStart:0
    property real trimEnd:duration
    readonly property real span:overview?Math.max(0.1,duration):10
    readonly property real offset:overview?0:position-5
    signal seek(real seconds)
    Canvas {
        id:plot;anchors.fill:parent
        onPaint:{
            const ctx=getContext("2d");ctx.clearRect(0,0,width,height);
            const mid=wave.overview?height/2:(height-28)/2,amp=wave.overview?height*0.4:(height-42)*0.45;
            if(wave.trimming){ctx.fillStyle="#33ffd60a";const x=(wave.trimStart-wave.offset)/wave.span*width;ctx.fillRect(x,0,(wave.trimEnd-wave.trimStart)/wave.span*width,height-(!wave.overview?28:0));}
            ctx.strokeStyle=wave.recording?"#ff453a":VoiceStyle.text;ctx.lineWidth=1;
            ctx.beginPath();
            for(let x=0;x<width;x+=3){
                const t=wave.offset+x/width*wave.span;
                if(t<0||t>wave.duration)continue;
                const i=Math.min(wave.peaks.length-1,Math.floor(t/Math.max(wave.duration,0.001)*wave.peaks.length));
                const h=Math.max(0.6,Math.pow(wave.peaks[i]||0,0.65)*amp);
                ctx.moveTo(x,mid-h);ctx.lineTo(x,mid+h);
            }
            ctx.stroke();
            if(!wave.overview){
                ctx.strokeStyle=VoiceStyle.line;ctx.fillStyle=VoiceStyle.secondary;ctx.font="11px '"+Theme.fontFamily+"'";ctx.textAlign="center";
                const base=Math.ceil(wave.offset);
                for(let i=base;i<=wave.offset+wave.span;i++){
                    if(i<0||i>wave.duration)continue;
                    const x=(i-wave.offset)/wave.span*width;
                    ctx.beginPath();ctx.moveTo(x,height-28);ctx.lineTo(x,height-21);ctx.stroke();
                    ctx.fillText(Math.floor(i/60)+":"+String(i%60).padStart(2,"0"),x,height-7);
                }
            }
        }
        Connections{target:VoiceStyle;function onDarkChanged(){plot.requestPaint();}}
    }
    Rectangle{width:2;height:parent.height-(wave.overview?0:28);x:(wave.position-wave.offset)/wave.span*parent.width-1;color:wave.recording?"#ff453a":VoiceStyle.accent;Rectangle{anchors.horizontalCenter:parent.horizontalCenter;y:-3;width:6;height:6;radius:3;color:parent.color}Rectangle{anchors.horizontalCenter:parent.horizontalCenter;anchors.bottom:parent.bottom;width:6;height:6;radius:3;color:parent.color}}
    MouseArea{anchors.fill:parent;enabled:!wave.recording;onPressed:m=>wave.seek(Math.max(0,Math.min(wave.duration,wave.offset+m.x/width*wave.span)));onPositionChanged:m=>{if(pressed)wave.seek(Math.max(0,Math.min(wave.duration,wave.offset+m.x/width*wave.span)));}}
    onPeaksChanged:plot.requestPaint()
    onDurationChanged:plot.requestPaint()
    onPositionChanged:plot.requestPaint()
    onTrimStartChanged:plot.requestPaint()
    onTrimEndChanged:plot.requestPaint()
    onTrimmingChanged:plot.requestPaint()
    onRecordingChanged:plot.requestPaint()
    onWidthChanged:plot.requestPaint()
    onHeightChanged:plot.requestPaint()
}
