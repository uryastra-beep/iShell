import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Controls.impl as Impl
import "../../"
import "Dates.js" as Dates
Item {
    id:row
    required property var task
    property color tint:RemindersStyle.accent
    property bool columnMode:false
    property bool selected:false
    signal toggleTask(string ident)
    signal editTask(var task)
    signal renameTask(string ident,string title)
    HoverHandler{id:rowHover}
    implicitHeight:Math.max(36,texts.implicitHeight+12)
    Rectangle{anchors.fill:parent;anchors.margins:columnMode?2:0;radius:columnMode?7:0;color:row.selected?RemindersStyle.selection:columnMode?RemindersStyle.hover:"transparent"}
    RowLayout {
        anchors.fill:parent;anchors.leftMargin:row.task.parent_id?32:0;spacing:10
        AbstractButton {
            id:complete;Layout.preferredWidth:22;Layout.preferredHeight:30;Accessible.name:(row.task.completed?"Marcar pendiente: ":"Completar: ")+row.task.title
            background:Rectangle{anchors.centerIn:parent;width:17;height:17;radius:9;color:row.task.completed?row.tint:"transparent";border.width:1;border.color:complete.activeFocus?row.tint:row.task.completed?row.tint:RemindersStyle.secondary}
            contentItem:Impl.IconImage{anchors.centerIn:parent;width:11;height:11;source:Qt.resolvedUrl("../../assets/sf/checkmark.svg");color:"white";visible:!!row.task.completed}
            onClicked:row.toggleTask(row.task.id)
        }
        ColumnLayout {
            id:texts;Layout.fillWidth:true;spacing:2
            TextField {
                id:titleField;Layout.fillWidth:true;text:row.task.title;selectByMouse:true;padding:0;topPadding:2;bottomPadding:2;implicitHeight:24
                font.family:Theme.fontFamily;font.pixelSize:14;font.strikeout:!!row.task.completed;color:activeFocus?(row.task.completed?RemindersStyle.secondary:RemindersStyle.text):"transparent"
                Text{anchors.fill:parent;visible:!titleField.activeFocus;text:row.task.title;elide:Text.ElideRight;verticalAlignment:Text.AlignVCenter;font:titleField.font;color:row.task.completed?RemindersStyle.secondary:RemindersStyle.text}
                background:Item{}
                onEditingFinished:if(text.trim()&&text!==row.task.title)row.renameTask(row.task.id,text)
                Keys.onReturnPressed:focus=false
                TapHandler{acceptedButtons:Qt.RightButton;onTapped:row.editTask(row.task)}
            }
            Text{Layout.fillWidth:true;visible:row.task.notes!=="";text:row.task.notes;maximumLineCount:2;elide:Text.ElideRight;wrapMode:Text.Wrap;color:RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:12}
            Text{Layout.fillWidth:true;visible:text!=="";text:(row.task.priority?"!".repeat(row.task.priority)+"  ":"")+(row.task.due?Dates.displayDate(row.task.due.substring(0,10))+(row.task.has_time?"  "+Dates.time(row.task.due):""):"")+(row.task.tags?"  "+row.task.tags:"");color:row.task.due&&row.task.due.substring(0,10)<Dates.day(new Date())&&!row.task.completed?"#ff453a":RemindersStyle.secondary;font.family:Theme.fontFamily;font.pixelSize:11;elide:Text.ElideRight}
        }
        Impl.IconImage{visible:!!row.task.flagged;Layout.preferredWidth:13;Layout.preferredHeight:15;source:Qt.resolvedUrl("../../assets/reminders/flag.fill.png");color:"#ff9f0a"}
        RemindersButton{symbol:"info.circle";opacity:rowHover.hovered||titleField.activeFocus||activeFocus?1:0;text:"Detalles de "+row.task.title;ink:row.tint;implicitWidth:28;implicitHeight:28;onClicked:row.editTask(row.task)}
    }
    Rectangle{visible:!row.columnMode;anchors.left:parent.left;anchors.leftMargin:32;anchors.right:parent.right;anchors.bottom:parent.bottom;height:1;color:RemindersStyle.line;opacity:0.45}
}
