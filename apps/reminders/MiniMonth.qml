import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "../../"
import "Dates.js" as Dates

Column {
    id: mini
    property date month: new Date()
    property date selectedDate: new Date()
    property int firstDay: 0
    property bool titleVisible: true
    property bool redTitle: false
    property bool fadeOutside: true
    property int dayHeight: 23
    property int textSize: 10
    signal picked(date date)
    spacing: 6
    Text {
        visible:mini.titleVisible
        width:parent.width;text:mini.month.toLocaleDateString(Qt.locale("es_CR"),mini.redTitle?"MMMM":"MMMM yyyy")
        color:mini.redTitle?RemindersStyle.accent:RemindersStyle.text;font.family:Theme.fontFamily;font.pixelSize:mini.redTitle?17:12;font.weight:mini.redTitle?Font.Normal:Font.DemiBold
    }
    Row {
        width:parent.width
        Repeater {model:7;Text{required property int index;width:mini.width/7;height:20;text:["D","L","M","M","J","V","S"][(index+mini.firstDay)%7];horizontalAlignment:Text.AlignHCenter;color:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:mini.textSize-1}}
    }
    Grid {
        columns:7;width:parent.width
        Repeater {
            model:Dates.cells(mini.month,mini.firstDay)
            delegate:AbstractButton {
                id:day
                required property var modelData
                width:mini.width/7;height:mini.dayHeight
                hoverEnabled:true;Accessible.name:modelData.toLocaleDateString(Qt.locale("es_CR"),"dddd d MMMM yyyy")
                readonly property bool today:Dates.same(modelData,new Date())
                readonly property bool chosen:Dates.same(modelData,mini.selectedDate)
                readonly property bool outside:modelData.getMonth()!==mini.month.getMonth()
                background:Rectangle {anchors.centerIn:parent;width:Math.min(22,day.height);height:width;radius:width/2;color:day.today?RemindersStyle.accent:day.chosen?RemindersStyle.selection:day.hovered?RemindersStyle.hover:"transparent"}
                contentItem:Text{text:day.modelData.getDate();horizontalAlignment:Text.AlignHCenter;verticalAlignment:Text.AlignVCenter;color:day.today?"white":day.outside?RemindersStyle.secondary:RemindersStyle.text;opacity:day.outside?0.4:1;font.family:Theme.fontFamily;font.pixelSize:mini.textSize}
                onClicked:mini.picked(modelData)
            }
        }
    }
}
