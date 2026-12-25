// One tray app in the dock: icon, magnification, hover label, left-click to open it
// (focus its window, else its Open/Show menu entry, else activate), right-click for its tray menu.
import QtQuick
import QtQuick.Layouts
import Quickshell

Item {
    id: trayIcon
    required property var dock
    readonly property QtObject theme: dock.theme

    required property var modelData
    required property int index

    readonly property string label: modelData.tooltipTitle || modelData.title || modelData.id || ""
    readonly property bool hovered: trayMouse.containsMouse
    readonly property real centre: dock.firstTrayCentre + index * (dock.iconSize + dock.iconGap)
    readonly property real size: dock.iconSize
        + (dock.maxIconSize - dock.iconSize) * dock.magnify * dock.falloff(Math.abs(dock.mouseBaseX - centre))

    property bool labelReady: false

    QsMenuOpener {
        id: menuOpener
        menu: trayIcon.modelData.hasMenu ? trayIcon.modelData.menu : null
    }

    function openApp() {
        const win = dock.trayWindowFor(modelData);
        if (win) {
            dock.focusWindow(win);
            return;
        }
        const entries = menuOpener.children ? menuOpener.children.values : [];
        for (let i = 0; i < entries.length; i++) {
            const e = entries[i];
            if (e.isSeparator || !e.enabled) continue;
            const t = (e.text || "").toLowerCase();
            if (/hide|close|quit|exit/.test(t)) continue;
            if (/open|show|restore/.test(t)) {
                e.triggered();
                return;
            }
        }
        modelData.activate();
    }

    // Grows from nothing when added, so neighbours make room smoothly.
    property real appear: 1
    Component.onCompleted: {
        if (dock.animateChanges) {
            appear = 0;
            appearAnim.start();
        }
    }
    NumberAnimation {
        id: appearAnim
        target: trayIcon
        property: "appear"
        to: 1
        duration: 240
        easing.type: Easing.OutCubic
    }

    // Slide to the new place when apps before it are added or removed (not on magnification).
    readonly property int slotsBefore: dock.appKeys.length + index
    property real slideX: 0
    property real oldX: 0
    property bool slidePending: false
    onSlotsBeforeChanged: {
        oldX = x;
        slidePending = true;
        slideExpire.restart();
    }
    onXChanged: {
        if (!slidePending) return;
        slidePending = false;
        slideAnim.stop();
        slideX = oldX - x + slideX;
        slideAnim.start();
    }
    Timer {
        id: slideExpire
        interval: 100
        onTriggered: trayIcon.slidePending = false
    }
    NumberAnimation {
        id: slideAnim
        target: trayIcon
        property: "slideX"
        to: 0
        duration: 260
        easing.type: Easing.OutCubic
    }
    transform: Translate { x: trayIcon.slideX }

    width: size * appear
    height: dock.maxIconSize

    // Decoded once at the largest size, as in DockAppIcon.
    Image {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: trayIcon.size
        height: trayIcon.size
        sourceSize: Qt.size(dock.maxIconSize, dock.maxIconSize)
        fillMode: Image.PreserveAspectFit
        source: dock.trayIconFor(trayIcon.modelData)
        asynchronous: true
        opacity: trayIcon.appear
        scale: trayIcon.appear
        transformOrigin: Item.Bottom
    }

    MouseArea {
        id: trayMouse
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: trayIcon.size
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onContainsMouseChanged: {
            trayIcon.labelReady = false;
            if (containsMouse) labelDelay.restart(); else labelDelay.stop();
        }
        onClicked: mouse => {
            trayIcon.labelReady = false;
            if (mouse.button === Qt.RightButton || trayIcon.modelData.onlyMenu) {
                if (trayIcon.modelData.hasMenu) menuPopup.visible = true;
            } else {
                trayIcon.openApp();
            }
        }
    }

    Timer {
        id: labelDelay
        interval: 500
        onTriggered: trayIcon.labelReady = true
    }

    PopupWindow {
        visible: trayIcon.labelReady && trayIcon.hovered && dock.revealed && !menuPopup.visible
        color: "transparent"

        anchor {
            window: dock
            item: trayIcon
            edges: Edges.Top
            gravity: Edges.Top
        }

        implicitWidth: labelCard.width
        implicitHeight: labelCard.height + 6

        Rectangle {
            id: labelCard
            width: labelText.implicitWidth + 16
            height: labelText.implicitHeight + 12
            radius: 10
            color: theme.popupBackground
            border.width: 1
            border.color: theme.border

            Text {
                id: labelText
                anchors.centerIn: parent
                text: trayIcon.label
                textFormat: Text.PlainText
                color: theme.text
                font.pixelSize: 12
                font.bold: true
            }
        }
    }

    // The app's tray menu; the dock stays shown while it is open.
    PopupWindow {
        id: menuPopup
        visible: false
        grabFocus: true
        color: "transparent"
        onVisibleChanged: dock.popupHover = visible
        Component.onDestruction: if (visible) dock.popupHover = false

        anchor {
            window: dock
            item: trayIcon
            edges: Edges.Top
            gravity: Edges.Top
        }

        implicitWidth: 220
        implicitHeight: menuCard.height + 6

        Rectangle {
            id: menuCard
            width: parent.width
            height: menuColumn.implicitHeight + 16
            radius: 10
            color: theme.popupBackground
            border.width: 1
            border.color: theme.border

            Column {
                id: menuColumn
                anchors {
                    left: parent.left
                    right: parent.right
                    top: parent.top
                    margins: 8
                }
                spacing: 2

                Repeater {
                    model: menuOpener.children

                    delegate: Item {
                        id: menuItem
                        required property var modelData

                        width: menuColumn.width
                        height: modelData.isSeparator ? 9 : 32

                        Rectangle {
                            visible: menuItem.modelData.isSeparator
                            anchors.left: parent.left
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            height: 1
                            color: theme.divider
                        }

                        Rectangle {
                            visible: !menuItem.modelData.isSeparator
                            anchors.fill: parent
                            radius: 6
                            color: menuMouse.containsMouse ? theme.hover : "transparent"

                            RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 10

                                Text {
                                    Layout.fillWidth: true
                                    text: menuItem.modelData.text
                                    textFormat: Text.PlainText
                                    color: menuItem.modelData.enabled ? theme.text : "#777777"
                                    font.pixelSize: 13
                                    elide: Text.ElideRight
                                }

                                Text {
                                    visible: menuItem.modelData.buttonType !== 0 && menuItem.modelData.checkState
                                    text: "✓"
                                    color: theme.text
                                    font.pixelSize: 13
                                }

                                Text {
                                    visible: menuItem.modelData.hasChildren
                                    text: "›"
                                    color: "#777777"
                                    font.pixelSize: 13
                                }
                            }

                            MouseArea {
                                id: menuMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                enabled: menuItem.modelData.enabled
                                onClicked: {
                                    menuItem.modelData.triggered();
                                    menuPopup.visible = false;
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
