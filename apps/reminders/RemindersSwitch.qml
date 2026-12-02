import QtQuick
import QtQuick.Controls
import "../../"
Switch {
    id:control
    implicitHeight:30;implicitWidth:95;spacing:8
    Accessible.name:text
    indicator:Rectangle {
        x:control.width-width;y:(control.height-height)/2;width:30;height:18;radius:9
        color:control.checked?RemindersStyle.accent:RemindersStyle.dark?"#555557":"#d1d1d3"
        border.width:control.activeFocus?1:0;border.color:RemindersStyle.accent
        Rectangle {x:control.checked?14:2;y:2;width:14;height:14;radius:7;color:"white";Behavior on x{NumberAnimation{duration:MacTokens.fastDuration;easing.type:Easing.OutCubic}}}
    }
    contentItem:Text{text:control.text;color:control.enabled?RemindersStyle.text:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:13;verticalAlignment:Text.AlignVCenter;rightPadding:38}
}
