// Right-click menu above a dock icon, in the style of the tray menu.
// entries: [{ text, run }], where run is called when the entry is clicked.
import QtQuick
import Quickshell

PopupWindow {
    id: menu
    required property var dockWindow
    required property Item target
    property var entries: []
    readonly property QtObject theme: dockWindow.theme
    readonly property bool dockShown: dockWindow.revealed

    visible: false
    grabFocus: true
    color: "transparent"

    onVisibleChanged: dockWindow.menuOpen = visible
    onDockShownChanged: if (!dockShown) visible = false
    Component.onDestruction: if (visible) dockWindow.menuOpen = false

    anchor {
        window: menu.dockWindow
        item: menu.target
        edges: Edges.Top
        gravity: Edges.Top
    }

    implicitWidth: 220
    implicitHeight: card.height + 6

    Rectangle {
        id: card
        width: parent.width
        height: column.implicitHeight + 16
        radius: 10
        color: menu.theme.popupBackground
        border.width: 1
        border.color: menu.theme.border

        Column {
            id: column
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 8
            }
            spacing: 2

            Repeater {
                model: menu.entries

                delegate: Rectangle {
                    id: row
                    required property var modelData
                    width: column.width
                    height: 32
                    radius: 6
                    color: rowMouse.containsMouse ? menu.theme.hover : "transparent"

                    Text {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: Text.AlignVCenter
                        text: row.modelData.text
                        textFormat: Text.PlainText
                        color: menu.theme.text
                        font.pixelSize: 13
                        elide: Text.ElideRight
                    }

                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            // Closed first: running the entry may remove this icon and its menu.
                            const run = row.modelData.run;
                            menu.visible = false;
                            run();
                        }
                    }
                }
            }
        }
    }
}
