// Shell Settings window: turn components on or off and set their shortcuts.
// Opened with `qs ipc call settings toggle` (the installed desktop file runs that).
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property bool open: false
    property string page: "components"

    readonly property QtObject theme: QtObject {
        readonly property color background: "#1a1a2e"
        readonly property color sidebar: "#181825"
        readonly property color card: "#40313244"
        readonly property color hover: "#5545475a"
        readonly property color border: "#26cdd6f4"
        readonly property color accent: "#89b4fa"
        readonly property color text: "#cdd6f4"
        readonly property color subText: "#a6adc8"
        readonly property color warning: "#f9e2af"
        readonly property color danger: "#f38ba8"
        readonly property color switchOff: "#45475a"
    }

    onOpenChanged: if (!open) ShellSettings.stopRecording()

    IpcHandler {
        target: "settings"

        function toggle(): void {
            root.open = !root.open;
        }

        function show(): void {
            root.open = true;
        }

        function hide(): void {
            root.open = false;
        }
    }

    component NavButton: Rectangle {
        id: nav
        property string label: ""
        property string pageId: ""
        readonly property bool current: root.page === pageId

        Layout.fillWidth: true
        height: 36
        radius: 8
        color: current ? root.theme.hover : (navMouse.containsMouse ? root.theme.card : "transparent")

        Text {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: parent.left
            anchors.leftMargin: 12
            text: nav.label
            color: nav.current ? root.theme.accent : root.theme.text
            font.pixelSize: 14
        }

        MouseArea {
            id: navMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.page = nav.pageId
        }
    }

    LazyLoader {
        active: root.open

        FloatingWindow {
            title: "Shell Settings"
            visible: true
            implicitWidth: 820
            implicitHeight: 560
            color: root.theme.background

            // Closed by the compositor (e.g. killactive): forget it so the next toggle reopens it.
            onVisibleChanged: if (!visible) root.open = false

            RowLayout {
                anchors.fill: parent
                spacing: 0

                Rectangle {
                    Layout.fillHeight: true
                    Layout.preferredWidth: 200
                    color: root.theme.sidebar

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 12
                        spacing: 4

                        Text {
                            Layout.bottomMargin: 12
                            Layout.leftMargin: 4
                            text: "Shell Settings"
                            color: root.theme.text
                            font.pixelSize: 17
                            font.bold: true
                        }

                        NavButton { label: "Components"; pageId: "components" }
                        NavButton { label: "Shortcuts"; pageId: "shortcuts" }

                        Item { Layout.fillHeight: true }
                    }
                }

                Item {
                    Layout.fillWidth: true
                    Layout.fillHeight: true

                    ComponentsPage {
                        anchors.fill: parent
                        theme: root.theme
                        visible: root.page === "components"
                    }

                    ShortcutsPage {
                        anchors.fill: parent
                        theme: root.theme
                        visible: root.page === "shortcuts"
                    }
                }
            }
        }
    }
}
