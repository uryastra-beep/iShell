import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl as Impl
import "../../"
ComboBox {
    id:control
    implicitHeight:28
    font.family:Theme.fontFamily;font.pixelSize:12
    leftPadding:8;rightPadding:24
    contentItem:Text{text:control.displayText;font:control.font;color:CalendarStyle.text;verticalAlignment:Text.AlignVCenter;elide:Text.ElideRight}
    indicator:Impl.IconImage{x:control.width-19;y:(control.height-12)/2;width:11;height:12;source:Qt.resolvedUrl("../../assets/sf/chevron.up.chevron.down.svg");color:CalendarStyle.secondary}
    background:Rectangle{radius:5;color:control.down?CalendarStyle.pressed:CalendarStyle.dark?"#38383a":"#efeff1";border.width:control.activeFocus?1:0;border.color:CalendarStyle.accent}
    delegate:ItemDelegate {
        required property int index
        width:control.width;implicitHeight:30;highlighted:control.highlightedIndex===index
        contentItem:Text{text:control.textAt(index);color:CalendarStyle.text;font:control.font;verticalAlignment:Text.AlignVCenter;elide:Text.ElideRight}
        background:Rectangle{radius:5;color:parent.highlighted?CalendarStyle.selection:"transparent"}
        onClicked:{control.currentIndex=index;control.activated(index);control.popup.close();}
    }
    popup:Popup {
        y:control.height+3;width:control.width;padding:5;popupType:Popup.Item
        implicitHeight:Math.min(contentItem.implicitHeight+10,240)
        background:Rectangle{radius:8;color:CalendarStyle.dark?"#303032":"#fafafa";border.color:CalendarStyle.line}
        contentItem:ListView{clip:true;implicitHeight:contentHeight;model:control.popup.visible?control.delegateModel:null;currentIndex:control.highlightedIndex;ScrollIndicator.vertical:ScrollIndicator{}}
    }
}
