import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets

Scope {
    id: root

    // ---- Theme / Palette ----------------------------------------------------
    property color bgColor: "#f01a1c27"
    property color cardColor: "#222538"
    property color itemHoverColor: "#2d324b"
    property color borderColor: "#353952"
    property color textColor: "#dcdfe7"
    property color subTextColor: "#7d85a0"
    property color accentColor: "#7aa2f7"

    property bool isVisible: false
    property int selectedIndex: 0

    function toggle() {
        root.isVisible = !root.isVisible;
        if (root.isVisible) {
            searchInput.text = "";
            engine.stop();
            engine.query = "";
            engine.resetFilters();
            root.selectedIndex = 0;
            searchInput.forceActiveFocus();
        } else {
            engine.stop();
        }
    }

    function hide() {
        root.isVisible = false;
        engine.stop();
    }

    function openItem(path, isFolder) {
        if (!path) return;
        if (isFolder) openFolder(path);
        else openByType(path);
        root.hide();
    }

    function openFolder(folder) {
        const browser = DesktopEntries.byId("ChaoticFiles");
        Quickshell.execDetached(browser ? [...browser.command, folder] : ["gio", "open", folder]);
    }

    // Asks for the default app by file type first: "gio open" alone prefers the app set for file:// links.
    function openByType(path) {
        Quickshell.execDetached(["sh", "-c", `
            type=$(LC_ALL=C gio info -a standard::content-type "$1" 2>/dev/null | sed -n 's/^ *standard::content-type: //p')
            app=$(LC_ALL=C gio mime "$type" 2>/dev/null | sed -n '1s/^Default application for .*: //p')
            [ -n "$app" ] && exec gtk-launch "$app" "$1"
            exec gio open "$1"`, "sh", path]);
    }

    // Opens the containing folder in ChaoticFiles with the item highlighted, starting ChaoticFiles if
    // needed. If another file manager holds the D-Bus name, only the folder is opened.
    function showInFolder(path) {
        if (!path) return;
        const folder = path.replace(/\/[^\/]*$/, "") || "/";
        const browser = DesktopEntries.byId("ChaoticFiles");
        root.hide();
        if (!browser) {
            openFolder(folder);
            return;
        }
        Quickshell.execDetached(["sh", "-c", `
            item=$1; folder=$2; shift 2
            name=org.freedesktop.FileManager1
            owner() {
                pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s $name 2>/dev/null | cut -d ' ' -f 2)
                [ -n "$pid" ] && cat "/proc/$pid/comm"
            }
            now=$(owner)
            if [ -z "$now" ]; then
                "$@" --dbus &
                for i in $(seq 100); do
                    now=$(owner)
                    [ -n "$now" ] && break
                    sleep 0.1
                done
            fi
            [ "$now" = appChaoticFiles ] || exec "$@" "$folder"
            exec busctl --user call $name /org/freedesktop/FileManager1 $name ShowItems ass 1 "$item" "" >/dev/null`,
            "sh", path, folder, ...browser.command]);
    }

    // Backend Search Engine instance
    SearchEngine {
        id: engine
        onReplaced: {
            root.selectedIndex = 0;
            root.lastPointer = null;
        }
    }

    // Selects a row only when the mouse really moved, not when a new row appears under it.
    property var lastPointer: null
    function pointAt(index, p) {
        if (lastPointer !== null && (p.x !== lastPointer.x || p.y !== lastPointer.y)) selectedIndex = index;
        lastPointer = p;
    }

    // ---- Window Layer -------------------------------------------------------
    PanelWindow {
        id: searchWindow
        visible: root.isVisible
        color: "transparent"
        focusable: true
        exclusionMode: ExclusionMode.Ignore

        anchors { top: true; bottom: true; left: true; right: true }

        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.namespace: "quickshell:search"
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive

        // Click outside closes the spotlight search
        MouseArea {
            anchors.fill: parent
            onClicked: root.hide()
        }

        // Spotlight Card
        Rectangle {
            id: cardRect
            width: 620
            height: mainCol.implicitHeight + 28
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height * 0.20
            radius: 16
            color: root.bgColor
            border.color: root.borderColor
            border.width: 1
            clip: true

            MouseArea {
                anchors.fill: parent
            }

            // Progress line on the bottom edge: the lowest 3 px of a card-shaped rectangle, so it
            // follows the rounded corners.
            Item {
                id: progressBar
                property real shown: engine.progress
                Behavior on shown {
                    enabled: engine.progress > 0
                    NumberAnimation { duration: 250; easing.type: Easing.OutCubic }
                }
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                width: parent.width * shown
                height: 3
                clip: true
                opacity: engine.isSearching ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400 } }

                Rectangle {
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    width: cardRect.width
                    height: cardRect.height
                    radius: cardRect.radius
                    color: root.accentColor
                }
            }

            Column {
                id: mainCol
                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                    margins: 14
                }
                spacing: 10

                // Top Input Row
                RowLayout {
                    id: searchInputRow
                    width: parent.width
                    spacing: 10

                    Text {
                        text: "\udb80\udf31"
                        font.pixelSize: 15
                        color: root.subTextColor
                    }

                    TextInput {
                        id: searchInput
                        Layout.fillWidth: true
                        font.pixelSize: 14
                        color: root.textColor
                        selectByMouse: true
                        activeFocusOnTab: true

                        Text {
                            anchors.fill: parent
                            text: "Search files..."
                            color: root.subTextColor
                            font.pixelSize: 14
                            visible: !searchInput.text && !searchInput.activeFocus
                        }

                        onTextChanged: {
                            engine.query = text;
                            root.selectedIndex = 0;
                        }

                        Keys.onDownPressed: {
                            if (root.selectedIndex < engine.results.count - 1) {
                                root.selectedIndex++;
                                resultView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                            }
                        }

                        Keys.onUpPressed: {
                            if (root.selectedIndex > 0) {
                                root.selectedIndex--;
                                resultView.positionViewAtIndex(root.selectedIndex, ListView.Contain);
                            }
                        }

                        Keys.onReturnPressed: {
                            if (root.selectedIndex < engine.results.count) {
                                const item = engine.results.get(root.selectedIndex);
                                root.openItem(item.path, item.type === "dir");
                            }
                        }

                        Keys.onEscapePressed: root.hide()
                    }

                    Text {
                        text: {
                            const n = engine.stale ? 0 : engine.results.count;
                            const items = n > 0 ? n + " items" : "";
                            return engine.isSearching ? ("Searching... " + items).trim() : items;
                        }
                        color: root.subTextColor
                        font.pixelSize: 11
                    }
                }

                // Category filter row
                RowLayout {
                    id: categoryRow
                    width: parent.width
                    spacing: 6

                    property var categories: [
                        { id: "all",      label: "All" },
                        { id: "folder",   label: "Folders" },
                        { id: "music",    label: "Music" },
                        { id: "video",    label: "Video" },
                        { id: "document", label: "Docs" }
                    ]

                    Repeater {
                        model: categoryRow.categories
                        delegate: Rectangle {
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            implicitHeight: 28
                            radius: 8
                            color: engine.selectedCategory === modelData.id ? root.accentColor : root.cardColor
                            border.color: root.borderColor
                            border.width: 1

                            Text {
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 11
                                color: engine.selectedCategory === modelData.id ? "#1a1c27" : root.subTextColor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    engine.selectedCategory = modelData.id;
                                    engine.extFilter = "all";
                                    root.selectedIndex = 0;
                                }
                            }
                        }
                    }
                }

                // Folder sub-filter row (hidden / normal)
                // Folder sub-filter row (hidden / normal)
                Flow {
                    id: folderSubRow
                    width: parent.width
                    spacing: 6
                    visible: engine.selectedCategory === "folder"

                    property var subFilters: [
                        { id: "all",    label: "All" },
                        { id: "normal", label: "Normal" },
                        { id: "hidden", label: "Hidden" }
                    ]

                    Repeater {
                        model: folderSubRow.subFilters
                        delegate: Rectangle {
                            required property var modelData
                            radius: 6
                            color: engine.folderFilter === modelData.id ? root.itemHoverColor : "transparent"
                            border.color: root.borderColor
                            border.width: 1
                            implicitWidth: subText.implicitWidth + 14
                            implicitHeight: 22

                            Text {
                                id: subText
                                anchors.centerIn: parent
                                text: modelData.label
                                font.pixelSize: 10
                                color: root.subTextColor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    engine.folderFilter = modelData.id;
                                    root.selectedIndex = 0;
                                }
                            }
                        }
                    }
                }

                // Extension sub-filter row — shared layout for music / video / document
                Flow {
                    id: extSubRow
                    width: parent.width
                    spacing: 6
                    visible: ["music", "video", "document"].includes(engine.selectedCategory)

                    property var extList: {
                        if (engine.selectedCategory === "music") return engine.musicExts;
                        if (engine.selectedCategory === "video") return engine.videoExts;
                        if (engine.selectedCategory === "document") return engine.docExts;
                        return [];
                    }
                    property var pills: ["all", ...extList]

                    Repeater {
                        model: extSubRow.pills
                        delegate: Rectangle {
                            required property var modelData
                            radius: 6
                            color: engine.extFilter === modelData ? root.itemHoverColor : "transparent"
                            border.color: root.borderColor
                            border.width: 1
                            implicitWidth: extText.implicitWidth + 14
                            implicitHeight: 22

                            Text {
                                id: extText
                                anchors.centerIn: parent
                                text: modelData === "all" ? "All" : modelData
                                font.pixelSize: 10
                                color: root.subTextColor
                            }

                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: {
                                    engine.extFilter = modelData;
                                    root.selectedIndex = 0;
                                }
                            }
                        }
                    }
                }

                // Divider line
                Rectangle {
                    width: parent.width
                    height: 1
                    color: root.borderColor
                    visible: engine.results.count > 0
                }

                // Results list
                ListView {
                    id: resultView
                    width: parent.width
                    height: Math.min(engine.results.count * 44, 350)
                    clip: true
                    spacing: 4
                    visible: engine.results.count > 0
                    model: engine.results

                    delegate: Rectangle {
                        id: itemCard
                        required property string path
                        required property string type
                        required property int index

                        width: resultView.width
                        height: 40
                        radius: 8
                        color: (root.selectedIndex === index) ? root.itemHoverColor : "transparent"

                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 12
                            anchors.rightMargin: folderButton.visible ? 44 : 12
                            spacing: 12

                            Text {
                                text: {
                                    const parts = itemCard.path.split("/");
                                    return parts[parts.length - 1] || itemCard.path;
                                }
                                color: (root.selectedIndex === index) ? root.textColor : "#b8bed3"
                                font.pixelSize: 13
                                font.weight: (root.selectedIndex === index) ? Font.DemiBold : Font.Normal
                                Layout.maximumWidth: parent.width * 0.45
                                elide: Text.ElideRight
                            }

                            Text {
                                Layout.fillWidth: true
                                text: itemCard.path
                                color: root.subTextColor
                                opacity: 0.65
                                font.pixelSize: 11
                                elide: Text.ElideMiddle
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onEntered: root.pointAt(itemCard.index, mapToItem(null, mouseX, mouseY))
                            onPositionChanged: mouse => root.pointAt(itemCard.index, mapToItem(null, mouse.x, mouse.y))
                            onClicked: root.openItem(itemCard.path, itemCard.type === "dir")
                        }

                        // Show in folder
                        Rectangle {
                            id: folderButton
                            visible: root.selectedIndex === itemCard.index
                            anchors.right: parent.right
                            anchors.rightMargin: 8
                            anchors.verticalCenter: parent.verticalCenter
                            width: 28
                            height: 28
                            radius: 6
                            color: folderMouse.containsMouse ? root.borderColor : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "\udb81\udf70"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 15
                                color: folderMouse.containsMouse ? root.accentColor : root.subTextColor
                            }

                            MouseArea {
                                id: folderMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.showInFolder(itemCard.path)
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "fileSearch"
        function toggle(): void { root.toggle(); }
        function show(): void { root.toggle(); }
        function hide(): void { root.hide(); }
    }
}
