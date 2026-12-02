import QtQuick
import QtQuick.Controls
import QtQuick.Controls.impl as Impl
import "../../"
ComboBox {
    id:control
    implicitHeight:28
    font.family:Theme.fontFamily;font.pixelSize:12
    leftPadding:8;rightPadding:24
    contentItem:Text{text:control.displayText;font:control.font;color:RemindersStyle.text;verticalAlignment:Text.AlignVCenter;elide:Text.ElideRight}
    indicator:Impl.IconImage{x:control.width-19;y:(control.height-12)/2;width:11;height:12;source:Qt.resolvedUrl("../../assets/sf/chevron.up.chevron.down.svg");color:RemindersStyle.secondary}
    background:Rectangle{radius:5;color:control.down?RemindersStyle.pressed:RemindersStyle.dark?"#38383a":"#efeff1";border.width:control.activeFocus?1:0;border.color:RemindersStyle.accent}
    delegate:ItemDelegate {
        required property int index
        width:control.width;implicitHeight:30;highlighted:control.highlightedIndex===index
        contentItem:Text{text:control.textAt(index);color:RemindersStyle.text;font:control.font;verticalAlignment:Text.AlignVCenter;elide:Text.ElideRight}
        background:Rectangle{radius:5;color:parent.highlighted?RemindersStyle.selection:"transparent"}
        onClicked:{control.currentIndex=index;control.activated(index);control.popup.close();}
    }
    popup:Popup {
        y:control.height+3;width:control.width;padding:5;popupType:Popup.Item
        implicitHeight:Math.min(contentItem.implicitHeight+10,240)
        background:Rectangle{radius:8;color:RemindersStyle.dark?"#303032":"#fafafa";border.color:RemindersStyle.line}
        contentItem:ListView{clip:true;implicitHeight:contentHeight;model:control.popup.visible?control.delegateModel:null;currentIndex:control.highlightedIndex;ScrollIndicator.vertical:ScrollIndicator{}}
    }
}
