import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../"

// Apple Account (the row at the top of the sidebar): picture and name, then Personal Information, iCloud and Family,
// then the devices. Everything comes from "account" in ~/.config/ishell/settings.json (name, email, phone, photo, icloud,
// family [{ name, email, photo }], devices [{ name, model }]); nothing is real account data, there is no Apple login here.
// A device whose model is "this" shows this PC's model, read from the DMI.
ColumnLayout {
    id: pane
    spacing: 14
    property string pcModel: ""
    property string open: ""      // which row is spread out: "info", "icloud" or "family"
    Process {
        running: true
        command: ["sh", "-c", "cat /sys/class/dmi/id/product_name 2>/dev/null"]
        stdout: StdioCollector { onStreamFinished: pane.pcModel = this.text.trim() }
    }

    // a round picture, or the first letter when there is no photo
    component Avatar: Rectangle {
        id: av
        property string photo: ""
        property string label: ""
        property real size: 40
        width: size; height: size; radius: size / 2
        color: photo !== "" ? "transparent" : Pal.field
        Image { anchors.fill: parent; visible: av.photo !== ""; asynchronous: true; smooth: true; mipmap: true
                sourceSize: Qt.size(av.size * 3, av.size * 3); source: av.photo !== "" ? "file://" + av.photo : ""; fillMode: Image.PreserveAspectCrop }
        Text { anchors.centerIn: parent; visible: av.photo === ""; text: av.label.charAt(0).toUpperCase(); color: Pal.dim
               font.family: Pal.font; font.pixelSize: av.size * 0.42; font.weight: Font.Medium }
    }
    component Chevron: Text { text: "\u203a"; color: Pal.dim; font.family: Pal.font; font.pixelSize: 18 }

    // ---------------------------------------------------------------- picture and name
    Item {
        Layout.fillWidth: true; Layout.preferredHeight: 150
        Avatar { id: big; anchors.horizontalCenter: parent.horizontalCenter; y: 6; size: 100
                 photo: Settings.accountPhoto; label: Settings.accountName }
        Text { anchors { horizontalCenter: parent.horizontalCenter; top: big.bottom; topMargin: 12 }
               text: Settings.accountName; color: Pal.text
               font.family: Pal.font; font.pixelSize: 20; font.weight: Font.DemiBold }
    }

    // ---------------------------------------------------------------- Personal Information
    Card {
        Layout.fillWidth: true
        SettingRow { title: I18n.tr("Personal Information"); clickable: true; separator: pane.open === "info"
            onActivated: pane.open = pane.open === "info" ? "" : "info"
            Chevron { rotation: pane.open === "info" ? 90 : 0; Behavior on rotation { NumberAnimation { duration: 140 } } } }
        Column {
            visible: pane.open === "info"; width: parent.width
            SettingRow { title: I18n.tr("Name"); Text { text: Settings.accountName; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 } }
            SettingRow { title: I18n.tr("Email"); Text { text: Settings.accountEmail; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 } }
            SettingRow { title: I18n.tr("Phone"); visible: Settings.accountPhone !== ""; separator: false
                         Text { text: Settings.accountPhone; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 } }
        }
    }

    // ---------------------------------------------------------------- iCloud and Family
    Card {
        Layout.fillWidth: true
        SettingRow { title: "iCloud"; visible: Settings.accountIcloud !== ""; clickable: true; separator: true
            onActivated: pane.open = pane.open === "icloud" ? "" : "icloud"
            Row { spacing: 8
                  Text { anchors.verticalCenter: parent.verticalCenter; text: Settings.accountIcloud; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
                  Chevron { anchors.verticalCenter: parent.verticalCenter; rotation: pane.open === "icloud" ? 90 : 0; Behavior on rotation { NumberAnimation { duration: 140 } } } } }
        Column {
            visible: pane.open === "icloud"; width: parent.width
            SettingRow { title: I18n.tr("Storage Plan"); subtitle: I18n.tr("Paid"); separator: true
                         Text { text: Settings.accountIcloud; color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 } }
        }
        SettingRow { title: "Family"; clickable: true; separator: false
            onActivated: pane.open = pane.open === "family" ? "" : "family"
            Row { spacing: 8
                  Text { anchors.verticalCenter: parent.verticalCenter; visible: Settings.accountFamily.length > 0
                         text: Settings.accountFamily.length + " " + (Settings.accountFamily.length === 1 ? I18n.tr("member") : I18n.tr("members")); color: Pal.dim; font.family: Pal.font; font.pixelSize: 13 }
                  Chevron { anchors.verticalCenter: parent.verticalCenter; rotation: pane.open === "family" ? 90 : 0; Behavior on rotation { NumberAnimation { duration: 140 } } } } }
        Column {
            visible: pane.open === "family"; width: parent.width
            Repeater {
                model: Settings.accountFamily
                delegate: Item {
                    required property var modelData
                    required property int index
                    width: parent.width; height: 56
                    Rectangle { anchors { left: parent.left; leftMargin: 14; right: parent.right; top: parent.top } height: 1; color: Pal.separator }
                    Avatar { id: fa; x: 14; anchors.verticalCenter: parent.verticalCenter; size: 34
                             photo: modelData.photo || ""; label: modelData.name || "" }
                    Column { anchors { left: fa.right; leftMargin: 12; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                        Text { width: parent.width; text: modelData.name || ""; elide: Text.ElideRight; color: Pal.text; font.family: Pal.font; font.pixelSize: 13 }
                        Text { width: parent.width; text: modelData.email || ""; elide: Text.ElideRight; color: Pal.dim; font.family: Pal.font; font.pixelSize: 11 } }
                }
            }
        }
    }

    // ---------------------------------------------------------------- devices
    Text { visible: Settings.accountDevices.length > 0; Layout.topMargin: 6; text: I18n.tr("Devices")
           color: Pal.text; font.family: Pal.font; font.pixelSize: 14; font.weight: Font.DemiBold }
    Card {
        visible: Settings.accountDevices.length > 0
        Layout.fillWidth: true
        Repeater {
            model: Settings.accountDevices
            delegate: Item {
                required property var modelData
                required property int index
                width: parent.width; height: 56
                Rectangle { visible: index > 0; anchors { left: parent.left; leftMargin: 14; right: parent.right; top: parent.top } height: 1; color: Pal.separator }
                // a phone wears the Apple Account picture (same as in Airdrop); a device can carry its own "photo" in settings.json
                readonly property string devPhoto: modelData.photo ? modelData.photo : (/iphone|ipad|phone|android/i.test((modelData.model || "") + " " + (modelData.name || "")) ? Settings.accountPhoto : "")
                Avatar { id: devAv; visible: devPhoto !== ""; x: 14; anchors.verticalCenter: parent.verticalCenter; size: 36; photo: devPhoto; label: modelData.name || "" }
                Column { anchors { left: parent.left; leftMargin: devPhoto !== "" ? 62 : 14; right: parent.right; rightMargin: 12; verticalCenter: parent.verticalCenter }
                    Text { width: parent.width; text: modelData.name || ""; elide: Text.ElideRight; color: Pal.text; font.family: Pal.font; font.pixelSize: 13 }
                    Text { width: parent.width; elide: Text.ElideRight; color: Pal.dim; font.family: Pal.font; font.pixelSize: 11
                           text: modelData.model === "this" ? (pane.pcModel !== "" ? I18n.tr("This") + " " + pane.pcModel : I18n.tr("This PC")) : (modelData.model || "") } }
            }
        }
    }
}
