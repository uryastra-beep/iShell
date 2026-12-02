import QtQuick
import QtQuick.Controls
import "../../"
CheckBox {
    id:check
    implicitHeight:26;spacing:7
    font.family:Theme.fontFamily;font.pixelSize:11
    indicator:Rectangle{x:0;y:(check.height-height)/2;width:13;height:13;radius:3;color:check.checked?RemindersStyle.accent:"transparent";border.width:1;border.color:check.checked?RemindersStyle.accent:RemindersStyle.secondary;Text{anchors.centerIn:parent;text:"✓";color:"white";font.pixelSize:11;visible:check.checked}}
    contentItem:Text{leftPadding:20;text:check.text;font:check.font;color:RemindersStyle.text;verticalAlignment:Text.AlignVCenter}
    background:Rectangle{color:"transparent";radius:5;border.width:check.activeFocus?1:0;border.color:RemindersStyle.accent}
}
