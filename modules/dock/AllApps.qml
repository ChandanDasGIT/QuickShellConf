// iPad-style "All Apps": every app A–Z as a grid, or as a list under letter headings, with search.
// Right-click an app to pin it to the dock or unpin it. The Grid / List choice is saved in stateDir.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets

PanelWindow {
    id: root

    property bool open: false
    property var pinned: []
    // Other windows (the dock) that may be clicked without closing this one.
    property var grabWith: []
    property string stateDir: ""
    property bool gridView: true
    property string query: ""
    property var menuEntry: null

    signal pinToggled(string appId)

    visible: open
    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell-allapps"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    implicitWidth: Math.round((screen ? screen.width : 1920) * 0.7)
    implicitHeight: Math.round((screen ? screen.height : 1080) * 0.7)

    QtObject {
        id: theme
        readonly property color background: "#f21a1a2e"
        readonly property color border: "#26cdd6f4"
        readonly property color field: "#40313244"
        readonly property color hover: "#5545475a"
        readonly property color accent: "#89b4fa"
        readonly property color text: "#cdd6f4"
        readonly property color subText: "#a6adc8"
        readonly property color menuBackground: "#f2181825"
        readonly property color scrollTrack: "#1acdd6f4"
        readonly property color scrollHandle: "#59cdd6f4"
        readonly property color scrollHandleHover: "#99cdd6f4"
    }

    readonly property var apps: [...DesktopEntries.applications.values]
        .filter(d => d.name && !d.noDisplay)
        .sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()))

    readonly property var shownApps: {
        const q = query.trim().toLowerCase();
        return q === "" ? apps : apps.filter(d => d.name.toLowerCase().includes(q));
    }

    // [{ letter, apps }] with "#" (names not starting with A–Z) first.
    readonly property var sections: {
        const groups = {};
        for (let i = 0; i < shownApps.length; i++) {
            const d = shownApps[i];
            let letter = d.name.charAt(0).toUpperCase();
            if (letter < "A" || letter > "Z") letter = "#";
            if (!groups[letter]) groups[letter] = [];
            groups[letter].push(d);
        }
        return Object.keys(groups).sort().map(k => ({ letter: k, apps: groups[k] }));
    }

    function iconFor(entry) {
        return (entry.icon && Quickshell.iconPath(entry.icon, true))
            || Quickshell.iconPath("application-x-executable", true)
            || Quickshell.iconPath("image-missing", true);
    }

    function setGridView(grid) {
        if (gridView === grid) return;
        gridView = grid;
        mkdirProc.running = true;
    }

    FileView {
        id: viewFile
        path: root.stateDir + "/allapps-view"
        printErrors: false
        onLoaded: root.gridView = text().trim() !== "list"
    }

    Process {
        id: mkdirProc
        command: ["mkdir", "-p", root.stateDir]
        onExited: viewFile.setText(root.gridView ? "grid\n" : "list\n")
    }

    function launch(entry) {
        if (!entry) return;
        entry.execute();
        open = false;
    }

    function showMenu(entry, item, x, y) {
        const p = item.mapToItem(card, x, y);
        menuEntry = entry;
        appMenu.x = Math.min(p.x, card.width - appMenu.width - 8);
        appMenu.y = Math.min(p.y, card.height - appMenu.height - 8);
    }

    onVisibleChanged: {
        if (visible) {
            menuEntry = null;
            search.text = "";
            sectionList.positionViewAtBeginning();
            appGrid.positionViewAtBeginning();
            search.forceActiveFocus();
            Qt.callLater(function() { grab.active = true });
        } else {
            grab.active = false;
        }
    }

    HyprlandFocusGrab {
        id: grab
        windows: [root].concat(root.grabWith)
        onActiveChanged: { if (!active) root.open = false }
    }

    // Room kept on the right of the grid and list for the scroll bar.
    readonly property int scrollBarSpace: 18

    component BigScrollBar: ScrollBar {
        id: bar
        policy: ScrollBar.AlwaysOn
        width: 12
        padding: 0
        // minimumSize is a fraction of the bar's length; keep the handle at least 48 px tall.
        minimumSize: Math.min(1, 48 / Math.max(1, height))

        background: Rectangle {
            implicitWidth: 12
            radius: 6
            color: theme.scrollTrack
        }

        contentItem: Rectangle {
            implicitWidth: 12
            radius: 6
            color: bar.pressed ? theme.accent : (bar.hovered ? theme.scrollHandleHover : theme.scrollHandle)
        }
    }

    component AppMouse: MouseArea {
        required property var entry
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) root.showMenu(entry, parent, mouse.x, mouse.y);
            else root.launch(entry);
        }
    }

    component AppTile: Rectangle {
        id: tile
        required property var modelData
        width: 104
        height: 104
        radius: 12
        color: tileMouse.containsMouse ? theme.hover : "transparent"

        IconImage {
            anchors.top: parent.top
            anchors.topMargin: 10
            anchors.horizontalCenter: parent.horizontalCenter
            width: 52
            height: 52
            source: root.iconFor(tile.modelData)
            asynchronous: true
        }

        Text {
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 6
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - 10
            height: 30
            text: tile.modelData.name
            textFormat: Text.PlainText
            color: theme.text
            font.pixelSize: 11
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignTop
        }

        AppMouse { id: tileMouse; entry: tile.modelData }
    }

    component AppRow: Rectangle {
        id: appRow
        required property var modelData
        width: ListView.view ? ListView.view.width : 0
        height: 40
        radius: 8
        color: rowMouse.containsMouse ? theme.hover : "transparent"

        IconImage {
            id: rowIcon
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 28
            height: 28
            source: root.iconFor(appRow.modelData)
            asynchronous: true
        }

        Text {
            anchors.left: rowIcon.right
            anchors.leftMargin: 12
            anchors.right: parent.right
            anchors.rightMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            text: appRow.modelData.name
            textFormat: Text.PlainText
            color: theme.text
            font.pixelSize: 14
            elide: Text.ElideRight
        }

        AppMouse { id: rowMouse; entry: appRow.modelData }
    }

    component ViewButton: Rectangle {
        id: viewButton
        property string label: ""
        property bool active: false
        signal activated()
        width: viewLabel.implicitWidth + 20
        height: 28
        radius: 7
        color: active ? theme.hover : (viewMouse.containsMouse ? theme.field : "transparent")

        Text {
            id: viewLabel
            anchors.centerIn: parent
            text: viewButton.label
            color: viewButton.active ? theme.accent : theme.subText
            font.pixelSize: 13
        }

        MouseArea {
            id: viewMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: viewButton.activated()
        }
    }

    Rectangle {
        id: card
        anchors.fill: parent
        radius: 18
        color: theme.background
        border.width: 1
        border.color: theme.border
        clip: true

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 18
            spacing: 12

            RowLayout {
                Layout.fillWidth: true
                spacing: 12

                Text {
                    text: "All Apps"
                    color: theme.text
                    font.pixelSize: 18
                    font.bold: true
                }

                Item { Layout.fillWidth: true }

                Rectangle {
                    Layout.preferredWidth: 280
                    Layout.preferredHeight: 32
                    radius: 8
                    color: theme.field
                    border.width: 1
                    border.color: search.activeFocus ? theme.accent : theme.border

                    TextInput {
                        id: search
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        anchors.rightMargin: 10
                        verticalAlignment: TextInput.AlignVCenter
                        color: theme.text
                        font.pixelSize: 14
                        clip: true
                        selectByMouse: true
                        onTextChanged: root.query = text

                        Text {
                            anchors.fill: parent
                            verticalAlignment: Text.AlignVCenter
                            text: "Search apps…"
                            color: theme.subText
                            font.pixelSize: 14
                            visible: search.text.length === 0
                        }

                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_Escape) {
                                if (root.menuEntry) root.menuEntry = null; else root.open = false;
                                event.accepted = true;
                            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                root.launch(root.shownApps[0]);
                                event.accepted = true;
                            }
                        }
                    }
                }

                Row {
                    spacing: 4
                    ViewButton { label: "Grid"; active: root.gridView; onActivated: root.setGridView(true) }
                    ViewButton { label: "List"; active: !root.gridView; onActivated: root.setGridView(false) }
                }
            }

            GridView {
                id: appGrid
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: root.gridView
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                cellWidth: (width - root.scrollBarSpace) / Math.max(1, Math.floor((width - root.scrollBarSpace) / 110))
                cellHeight: 112
                model: (root.open && root.gridView) ? root.shownApps : []
                ScrollBar.vertical: BigScrollBar {}

                delegate: Item {
                    id: cell
                    required property var modelData
                    width: appGrid.cellWidth
                    height: appGrid.cellHeight

                    AppTile {
                        anchors.centerIn: parent
                        modelData: cell.modelData
                    }
                }
            }

            ListView {
                id: sectionList
                Layout.fillWidth: true
                Layout.fillHeight: true
                visible: !root.gridView
                clip: true
                spacing: 14
                boundsBehavior: Flickable.StopAtBounds
                model: (root.open && !root.gridView) ? root.sections : []
                ScrollBar.vertical: BigScrollBar {}

                delegate: Column {
                    id: section
                    required property var modelData
                    width: ListView.view.width - root.scrollBarSpace
                    spacing: 6

                    Text {
                        text: section.modelData.letter
                        color: theme.accent
                        font.pixelSize: 15
                        font.bold: true
                        leftPadding: 4
                    }

                    ListView {
                        width: parent.width
                        height: contentHeight
                        interactive: false
                        spacing: 2
                        model: section.modelData.apps
                        delegate: AppRow {}
                    }
                }
            }
        }

        Text {
            anchors.centerIn: parent
            visible: root.sections.length === 0
            text: "No apps found"
            color: theme.subText
            font.pixelSize: 14
        }

        // Clicking anywhere else in the window closes the right-click menu.
        MouseArea {
            anchors.fill: parent
            visible: root.menuEntry !== null
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: root.menuEntry = null
        }

        Rectangle {
            id: appMenu
            visible: root.menuEntry !== null
            width: 180
            height: 40
            radius: 10
            color: theme.menuBackground
            border.width: 1
            border.color: theme.border

            Rectangle {
                anchors.fill: parent
                anchors.margins: 6
                radius: 6
                color: menuMouse.containsMouse ? theme.hover : "transparent"

                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    text: (root.menuEntry && root.pinned.indexOf(root.menuEntry.id) !== -1) ? "Unpin from Dock" : "Pin to Dock"
                    color: theme.text
                    font.pixelSize: 13
                }

                MouseArea {
                    id: menuMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        root.pinToggled(root.menuEntry.id);
                        root.menuEntry = null;
                    }
                }
            }
        }
    }
}
