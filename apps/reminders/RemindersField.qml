import QtQuick
import QtQuick.Controls
import "../../"
TextField {
    id:field
    implicitHeight:28
    leftPadding:7;rightPadding:7;topPadding:5;bottomPadding:5
    font.family:Theme.fontFamily;font.pixelSize:12
    color:RemindersStyle.text;placeholderTextColor:RemindersStyle.secondary
    selectionColor:RemindersStyle.selection;selectedTextColor:RemindersStyle.text
    selectByMouse:true
    background:Rectangle{radius:MacTokens.fieldRadius;color:RemindersStyle.dark?"#38383a":"#efeff1";border.width:field.activeFocus?1:0;border.color:RemindersStyle.accent}
}
