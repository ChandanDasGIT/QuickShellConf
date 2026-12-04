// The All Apps icon at the right end of the dock, with its hover label.
import QtQuick
import Quickshell

Item {
    id: allAppsButton
    required property var dock
    required property var allApps
    readonly property QtObject theme: dock.theme

    readonly property bool hovered: allAppsMouse.containsMouse
    property bool labelReady: false
    readonly property real size: dock.iconSize
        + (dock.maxIconSize - dock.iconSize) * dock.magnify * dock.falloff(Math.abs(dock.mouseBaseX - dock.allAppsCentre))

    // Slide when apps are added or removed in front of it.
    readonly property int appCount: dock.appKeys.length
    property real slideX: 0
    property real oldX: 0
    property bool slidePending: false
    onAppCountChanged: {
        oldX = x;
        slidePending = true;
        allAppsSlideExpire.restart();
    }
    onXChanged: {
        if (!slidePending) return;
        slidePending = false;
        allAppsSlide.stop();
        slideX = oldX - x + slideX;
        allAppsSlide.start();
    }
    Timer {
        id: allAppsSlideExpire
        interval: 100
        onTriggered: allAppsButton.slidePending = false
    }
    NumberAnimation {
        id: allAppsSlide
        target: allAppsButton
        property: "slideX"
        to: 0
        duration: 260
        easing.type: Easing.OutCubic
    }
    transform: Translate { x: allAppsButton.slideX }

    width: size
    height: dock.maxIconSize

    // Drawn, so it never depends on the icon theme.
    Rectangle {
        anchors.bottom: parent.bottom
        anchors.horizontalCenter: parent.horizontalCenter
        width: allAppsButton.size
        height: allAppsButton.size
        radius: width * 0.22
        color: "#313244"
        border.width: 1
        border.color: theme.border

        Grid {
            anchors.centerIn: parent
            columns: 3
            spacing: allAppsButton.size * 0.08

            Repeater {
                model: ["#f38ba8", "#fab387", "#f9e2af", "#a6e3a1", "#89b4fa", "#cba6f7", "#94e2d5", "#89dceb", "#f5c2e7"]
                delegate: Rectangle {
                    required property string modelData
                    width: allAppsButton.size * 0.18
                    height: width
                    radius: width * 0.3
                    color: modelData
                }
            }
        }
    }

    Rectangle {
        visible: allApps.open
        width: 4
        height: 4
        radius: 2
        color: theme.accent
        anchors.top: parent.bottom
        anchors.topMargin: (dock.pad - height) / 2
        anchors.horizontalCenter: parent.horizontalCenter
    }

    MouseArea {
        id: allAppsMouse
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: allAppsButton.size
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: allApps.open = !allApps.open
        onContainsMouseChanged: {
            allAppsButton.labelReady = false;
            if (containsMouse) allAppsLabelDelay.restart(); else allAppsLabelDelay.stop();
        }
    }

    Timer {
        id: allAppsLabelDelay
        interval: 500
        onTriggered: allAppsButton.labelReady = true
    }

    PopupWindow {
        visible: allAppsButton.labelReady && allAppsButton.hovered && dock.revealed && !allApps.open
        color: "transparent"

        anchor {
            window: dock
            item: allAppsButton
            edges: Edges.Top
            gravity: Edges.Top
        }

        implicitWidth: allAppsLabel.width
        implicitHeight: allAppsLabel.height + 6

        Rectangle {
            id: allAppsLabel
            width: allAppsText.implicitWidth + 16
            height: allAppsText.implicitHeight + 12
            radius: 10
            color: theme.popupBackground
            border.width: 1
            border.color: theme.border

            Text {
                id: allAppsText
                anchors.centerIn: parent
                text: "All Apps"
                color: theme.text
                font.pixelSize: 12
                font.bold: true
            }
        }
    }
}
