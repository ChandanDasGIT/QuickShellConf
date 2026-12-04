// Components page: an on/off switch per component. Components that can't be unloaded
// show a greyed-out switch marked "Always on".
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page

    property QtObject theme

    component ToggleSwitch: Item {
        id: sw
        property bool checked: false
        property bool interactive: true
        signal toggled()

        width: 46
        height: 26
        opacity: interactive ? 1 : 0.4

        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: sw.checked ? page.theme.accent : page.theme.switchOff
            Behavior on color { ColorAnimation { duration: 150 } }

            Rectangle {
                width: 20
                height: 20
                radius: 10
                y: 3
                x: sw.checked ? parent.width - width - 3 : 3
                color: "#ffffff"
                Behavior on x { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
            }
        }

        MouseArea {
            anchors.fill: parent
            enabled: sw.interactive
            cursorShape: sw.interactive ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: sw.toggled()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 16

        ColumnLayout {
            spacing: 4

            Text {
                text: "Components"
                color: page.theme.text
                font.pixelSize: 20
                font.bold: true
            }

            Text {
                text: "Changes apply immediately."
                color: page.theme.subText
                font.pixelSize: 13
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            model: ShellSettings.componentList
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool on: !modelData.canDisable || ShellSettings.isEnabled(modelData.id)

                width: ListView.view.width
                height: Math.max(64, textCol.implicitHeight + 24)
                radius: 10
                color: page.theme.card
                border.width: 1
                border.color: page.theme.border

                ColumnLayout {
                    id: textCol
                    anchors.left: parent.left
                    anchors.right: controls.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    spacing: 3

                    Text {
                        text: row.modelData.name
                        color: page.theme.text
                        font.pixelSize: 15
                        font.bold: true
                    }

                    Text {
                        Layout.fillWidth: true
                        text: row.modelData.description
                        color: page.theme.subText
                        font.pixelSize: 12
                        wrapMode: Text.Wrap
                    }
                }

                Row {
                    id: controls
                    anchors.right: parent.right
                    anchors.rightMargin: 16
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 10

                    Text {
                        visible: !row.modelData.canDisable
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Always on"
                        color: page.theme.subText
                        font.pixelSize: 12
                    }

                    ToggleSwitch {
                        checked: row.on
                        interactive: row.modelData.canDisable
                        onToggled: ShellSettings.setEnabled(row.modelData.id, !row.on)
                    }
                }
            }
        }
    }
}
