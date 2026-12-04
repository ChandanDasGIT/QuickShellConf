// One app in the dock: icon, running dot, magnification, add / reorder animation,
// left-click to open or focus, right-click to pin or unpin, and the hover popup
// with a live thumbnail per window (click to focus, × to close).
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets

Item {
    id: app
    required property var dock
    readonly property QtObject theme: dock.theme

    required property string modelData
    required property int index

    readonly property string key: modelData
    readonly property var entry: dock.entryFor(key)
    readonly property var windows: dock.windowsFor(key)
    readonly property bool running: windows.length > 0
    readonly property bool focused: windows.some(w => w.activated)
    readonly property bool isPinned: dock.pinned.indexOf(key) !== -1
    readonly property string appId: running ? windows[0].wayland.appId : key
    readonly property string label: entry ? entry.name : appId
    readonly property bool hovered: appMouse.containsMouse
    readonly property bool popupHovered: previewHover.hovered

    // Preview: shown after the mouse rests on the icon, kept while the mouse
    // is on the icon or the popup, with a short grace to cross between them.
    property bool previewReady: false
    readonly property bool showPreview: previewReady && dock.revealed
        && (hovered || popupHovered || previewGrace.running)

    function updatePreview() {
        if (hovered || popupHovered) {
            previewGrace.stop();
            if (hovered && !previewReady) previewDelay.restart();
        } else {
            previewDelay.stop();
            if (previewReady) previewGrace.restart();
        }
    }
    onHoveredChanged: updatePreview()
    onPopupHoveredChanged: {
        dock.popupHover = popupHovered;
        updatePreview();
    }
    // Removed (e.g. its last window was closed) while the mouse was on its popup.
    Component.onDestruction: if (popupHovered) dock.popupHover = false

    readonly property bool afterPinSeparator: dock.showPinSeparator && index >= dock.pinned.length
    readonly property int leadingGap: (dock.showPinSeparator && index === dock.pinned.length) ? dock.pinSeparatorBlock : 0
    readonly property real centre: index * (dock.iconSize + dock.iconGap) + dock.iconSize / 2
        + (afterPinSeparator ? dock.pinSeparatorBlock : 0)
    readonly property real size: dock.iconSize
        + (dock.maxIconSize - dock.iconSize) * dock.magnify * dock.falloff(Math.abs(dock.mouseBaseX - centre))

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
        target: app
        property: "appear"
        to: 1
        duration: 240
        easing.type: Easing.OutCubic
    }

    // Slide to the new place when the order changes (not on magnification).
    property real slideX: 0
    property real oldX: 0
    property bool slidePending: false
    onIndexChanged: {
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
        onTriggered: app.slidePending = false
    }
    NumberAnimation {
        id: slideAnim
        target: app
        property: "slideX"
        to: 0
        duration: 260
        easing.type: Easing.OutCubic
    }
    transform: Translate { x: app.slideX }

    width: size * appear + leadingGap
    height: dock.maxIconSize

    Rectangle {
        visible: app.leadingGap > 0
        x: Math.floor(dock.separatorWidth / 2)
        anchors.bottom: parent.bottom
        anchors.bottomMargin: dock.iconSize * 0.125
        width: 1
        height: dock.iconSize * 0.75
        color: theme.divider
    }

    // The icon's own column, right of the separator gap.
    Item {
        id: slot
        x: app.leadingGap
        width: app.size * app.appear
        height: parent.height
    }

    IconImage {
        id: icon
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: slot.horizontalCenter
        width: app.size
        height: app.size
        source: dock.iconPathFor(app.entry, app.appId)
        asynchronous: true
        opacity: app.appear
        scale: app.appear
        transformOrigin: Item.Bottom

        Rectangle {
            visible: app.isPinned
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.topMargin: -2
            anchors.rightMargin: -2
            width: Math.round(app.size * 0.34)
            height: width
            radius: width / 2
            color: theme.accent
            border.width: 1
            border.color: theme.background

            Text {
                anchors.centerIn: parent
                text: "\uf08d"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: Math.round(parent.width * 0.6)
                color: theme.background
            }
        }
    }

    Rectangle {
        visible: app.running
        width: 4
        height: 4
        radius: 2
        color: app.focused ? theme.accent : theme.dot
        anchors.top: parent.bottom
        anchors.topMargin: (dock.pad - height) / 2
        anchors.horizontalCenter: slot.horizontalCenter
    }

    MouseArea {
        id: appMouse
        anchors.left: slot.left
        anchors.right: slot.right
        anchors.bottom: parent.bottom
        height: app.size
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onPressed: mouse => {
            if (mouse.button === Qt.RightButton && (app.entry || app.isPinned))
                dock.togglePin(app.key);
        }
        onClicked: mouse => {
            if (mouse.button !== Qt.LeftButton) return;
            app.previewReady = false;
            dock.activateApp(app.entry, app.windows);
        }
    }

    Timer {
        id: previewDelay
        interval: 500
        onTriggered: app.previewReady = true
    }

    Timer {
        id: previewGrace
        interval: 300
        onTriggered: {
            if (!app.hovered && !app.popupHovered) app.previewReady = false;
        }
    }

    // App name, plus a live thumbnail of each window: click to focus, × to close.
    PopupWindow {
        id: preview
        visible: app.showPreview
        color: "transparent"

        anchor {
            window: dock
            item: slot
            edges: Edges.Top
            gravity: Edges.Top
        }

        implicitWidth: previewCard.width
        implicitHeight: previewCard.height + 6

        Item {
            anchors.fill: parent
            HoverHandler { id: previewHover }

            Rectangle {
                id: previewCard
                width: previewCol.implicitWidth + 16
                height: previewCol.implicitHeight + 12
                radius: 10
                color: theme.popupBackground
                border.width: 1
                border.color: theme.border

                Column {
                    id: previewCol
                    anchors.centerIn: parent
                    spacing: 6

                    Text {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: app.label
                        textFormat: Text.PlainText
                        color: theme.text
                        font.pixelSize: 12
                        font.bold: true
                    }

                    Row {
                        visible: app.running
                        spacing: 6

                        Repeater {
                            model: app.windows

                            delegate: Rectangle {
                                id: winCard
                                required property var modelData
                                readonly property bool hot: cardMouse.containsMouse || closeMouse.containsMouse

                                width: 208
                                height: winCol.implicitHeight + 8
                                radius: 8
                                color: hot ? theme.hover : "transparent"

                                Column {
                                    id: winCol
                                    x: 4
                                    y: 4
                                    spacing: 4

                                    ScreencopyView {
                                        width: 200
                                        height: 120
                                        captureSource: preview.visible ? winCard.modelData.wayland : null
                                        live: preview.visible
                                        paintCursor: false
                                    }

                                    Text {
                                        width: 200
                                        text: winCard.modelData.title || ""
                                        textFormat: Text.PlainText
                                        color: theme.text
                                        font.pixelSize: 10
                                        elide: Text.ElideRight
                                        horizontalAlignment: Text.AlignHCenter
                                    }
                                }

                                MouseArea {
                                    id: cardMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: {
                                        app.previewReady = false;
                                        dock.focusWindow(winCard.modelData);
                                    }
                                }

                                Rectangle {
                                    visible: winCard.hot
                                    anchors.top: parent.top
                                    anchors.right: parent.right
                                    anchors.margins: 8
                                    width: 22
                                    height: 22
                                    radius: 11
                                    color: closeMouse.containsMouse ? theme.closeHover : theme.closeIdle

                                    Text {
                                        anchors.centerIn: parent
                                        text: "✕"
                                        color: "#ffffff"
                                        font.pixelSize: 11
                                    }

                                    MouseArea {
                                        id: closeMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: {
                                        app.dock.holdAfterClose();
                                        winCard.modelData.wayland.close();
                                    }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
