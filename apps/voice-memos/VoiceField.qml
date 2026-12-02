import QtQuick
import QtQuick.Controls
import "../../"
TextField {
    id:field
    implicitHeight:28
    leftPadding:7;rightPadding:7;topPadding:5;bottomPadding:5
    font.family:Theme.fontFamily;font.pixelSize:12
    color:VoiceStyle.text;placeholderTextColor:VoiceStyle.secondary
    selectionColor:VoiceStyle.selection;selectedTextColor:VoiceStyle.text
    selectByMouse:true
    background:Rectangle{radius:MacTokens.fieldRadius;color:VoiceStyle.dark?"#38383a":"#efeff1";border.width:field.activeFocus?1:0;border.color:VoiceStyle.accent}
}
