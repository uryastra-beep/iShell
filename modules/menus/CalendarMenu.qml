import QtQuick
import "../../"
import "../../components"

// Clock menu: a month calendar with previous / next.
GlassPanel {
    id: m
    width: 252
    pad: 12
    signal done()

    readonly property var today: new Date()
    property int year: today.getFullYear()
    property int month: today.getMonth()
    readonly property var loc: Qt.locale(I18n.es ? "es_ES" : "en_US")
    // Monday first in Spanish, Sunday first in English
    readonly property int firstDay: I18n.es ? 1 : 0
    readonly property int lead: (new Date(year, month, 1).getDay() - firstDay + 7) % 7
    readonly property int days: new Date(year, month + 1, 0).getDate()

    function shift(d) {
        const x = new Date(year, month + d, 1);
        year = x.getFullYear(); month = x.getMonth();
    }

    Column {
        width: parent.width
        spacing: 6
        Item {
            width: parent.width; height: 24
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: m.loc.monthName(m.month, Locale.LongFormat) + " " + m.year
                color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: 14; font.weight: Font.DemiBold
            }
            Row {
                anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                spacing: 2
                Repeater {
                    model: [{ g: "\u{f0141}", d: -1 }, { g: "\u{f0142}", d: 1 }]
                    delegate: Rectangle {
                        required property var modelData
                        width: 24; height: 24; radius: 6
                        color: ar.containsMouse ? Theme.hover : "transparent"
                        Text { anchors.centerIn: parent; text: parent.modelData.g; color: Theme.fg; font.family: Theme.iconFont; font.pixelSize: 15 }
                        MouseArea { id: ar; anchors.fill: parent; hoverEnabled: true; onClicked: m.shift(parent.modelData.d) }
                    }
                }
            }
        }
        Grid {
            columns: 7
            width: parent.width
            Repeater {
                model: 7
                delegate: Text {
                    required property int index
                    width: parent.width / 7; horizontalAlignment: Text.AlignHCenter
                    text: m.loc.dayName((index + m.firstDay) % 7, Locale.NarrowFormat).toUpperCase()
                    color: Theme.fgDim; font.family: Theme.fontFamily; font.pixelSize: 10; font.weight: Font.DemiBold
                }
            }
            Repeater {
                model: m.lead + m.days
                delegate: Item {
                    required property int index
                    readonly property int day: index - m.lead + 1
                    readonly property bool isToday: day === m.today.getDate() && m.month === m.today.getMonth() && m.year === m.today.getFullYear()
                    width: parent.width / 7; height: 28
                    Rectangle { visible: parent.isToday; anchors.centerIn: parent; width: 24; height: 24; radius: 12; color: Theme.blue }
                    Text {
                        anchors.centerIn: parent
                        visible: parent.day >= 1
                        text: parent.day
                        color: Theme.fg; font.family: Theme.fontFamily; font.pixelSize: Theme.textSize
                        font.weight: parent.isToday ? Font.DemiBold : Font.Normal
                    }
                }
            }
        }
    }
}
