import QtQuick
import QtQuick.Controls
import "../../"
TextField {
    id:field
    implicitHeight:28
    leftPadding:7;rightPadding:7;topPadding:5;bottomPadding:5
    font.family:Theme.fontFamily;font.pixelSize:12
    color:CalendarStyle.text;placeholderTextColor:CalendarStyle.secondary
    selectionColor:CalendarStyle.selection;selectedTextColor:CalendarStyle.text
    selectByMouse:true
    background:Rectangle{radius:5;color:CalendarStyle.dark?"#38383a":"#efeff1";border.width:field.activeFocus?1:0;border.color:CalendarStyle.accent}
}
