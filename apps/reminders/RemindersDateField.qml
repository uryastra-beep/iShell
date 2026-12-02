import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.impl as Impl
import "../../"
import "Dates.js" as Dates
RemindersField {
    id:field
    rightPadding:25
    placeholderText:"DD/MM/AAAA"
    property date shownMonth:new Date()
    Impl.IconImage{x:field.width-19;y:(field.height-10)/2;width:10;height:10;source:Qt.resolvedUrl("../../assets/sf/chevron.down.svg");color:RemindersStyle.secondary}
    MouseArea{anchors.right:parent.right;anchors.top:parent.top;anchors.bottom:parent.bottom;width:25;onClicked:{const iso=Dates.isoDate(field.text);field.shownMonth=iso?Dates.date(iso):new Date();picker.open();}}
    Popup {
        id:picker;x:0;y:field.height+4;width:238;padding:12;popupType:Popup.Item;focus:true
        background:Rectangle{radius:12;color:RemindersStyle.dark?"#303032":"#fafafa";border.color:RemindersStyle.line}
        contentItem:Column {
            spacing:6
            RowLayout{width:parent.width;RemindersButton{symbol:"chevron.left";vector:true;text:"Mes anterior";implicitWidth:22;onClicked:field.shownMonth=new Date(field.shownMonth.getFullYear(),field.shownMonth.getMonth()-1,1,12)}Text{Layout.fillWidth:true;text:field.shownMonth.toLocaleDateString(Qt.locale("es_CR"),"MMMM yyyy");color:RemindersStyle.text;horizontalAlignment:Text.AlignHCenter;font.family:Theme.fontFamily;font.pixelSize:12}RemindersButton{symbol:"chevron.right";vector:true;text:"Mes siguiente";implicitWidth:22;onClicked:field.shownMonth=new Date(field.shownMonth.getFullYear(),field.shownMonth.getMonth()+1,1,12)}}
            MiniMonth{width:parent.width;month:field.shownMonth;titleVisible:false;selectedDate:Dates.isoDate(field.text)?Dates.date(Dates.isoDate(field.text)):new Date();firstDay:RemindersStyle.weekStart;dayHeight:25;textSize:11;onPicked:d=>{field.text=Dates.displayDate(Dates.day(d));picker.close();}}
        }
    }
}
