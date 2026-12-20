// Audio popup under the bar's volume segment: output and input device + volume,
// and one volume row per app that is playing sound (all of an app's streams move together).
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.Pipewire
import Quickshell.Widgets

PopupWindow {
    id: mixer

    property Item anchorItem: null
    signal openAdvanced()

    visible: false
    color: "transparent"

    anchor {
        item: mixer.anchorItem
        edges: Edges.Bottom
        gravity: Edges.Bottom
    }

    implicitWidth: 340
    implicitHeight: card.height + 6

    // Clicking the volume segment to close also clears the focus grab first; without this the
    // same click would reopen the popup.
    property real closedAt: 0

    function toggle() {
        if (visible) visible = false;
        else if (Date.now() - closedAt > 250) visible = true;
    }

    readonly property var nodes: Pipewire.nodes.values
    readonly property var sinks: nodes.filter(n => n.isSink && !n.isStream && n.audio)
    readonly property var sources: nodes.filter(n => !n.isSink && !n.isStream && n.audio
        && !String((n.properties || {})["media.class"] || "").includes("Internal"))
    readonly property var appStreams: nodes.filter(n => n.isStream && n.isSink && n.audio && !hiddenStream(n))
    readonly property var recordingStreams: nodes.filter(n => n.isStream && !n.isSink && n.audio && !hiddenStream(n))
    readonly property var appGroups: groupByApp(appStreams)
    readonly property var recordingGroups: groupByApp(recordingStreams)

    // [{ name, streams }] in first-seen order, one entry per app.
    function groupByApp(list) {
        const groups = [];
        const byName = {};
        for (let i = 0; i < list.length; i++) {
            const name = appName(list[i]);
            const k = name.toLowerCase();
            if (!byName[k]) {
                byName[k] = { name: name, streams: [] };
                groups.push(byName[k]);
            }
            byName[k].streams.push(list[i]);
        }
        return groups;
    }

    function groupDetail(group) {
        return group.streams.length > 1 ? group.streams.length + " streams" : mediaName(group.streams[0]);
    }

    // cava is the bar's own visualiser; speech-dispatcher keeps a silent stream open.
    function hiddenStream(n) {
        const a = appName(n).toLowerCase();
        return a === "cava" || a.startsWith("speech-dispatcher");
    }

    function appName(n) {
        const p = n.properties || {};
        return p["application.name"] || n.description || n.name || "Unknown";
    }

    function mediaName(n) {
        const t = String((n.properties || {})["media.name"] || "");
        const generic = ["playback", "audio stream", "output", "audio"];
        return (t === appName(n) || generic.indexOf(t.toLowerCase()) !== -1) ? "" : t;
    }

    function deviceName(n) {
        return n ? (n.description || n.nickname || n.name) : "None";
    }

    function appIcon(n) {
        const p = n.properties || {};
        const names = [p["application.icon-name"], p["application.process.binary"]];
        const name = appName(n);
        const entry = DesktopEntries.heuristicLookup(name)
            || DesktopEntries.applications.values.find(d => d.name === name);
        if (entry && entry.icon) names.unshift(entry.icon);
        for (let i = 0; i < names.length; i++) {
            if (!names[i]) continue;
            const path = Quickshell.iconPath(names[i], true);
            if (path) return path;
        }
        return "";
    }

    // Every node, not only the ones already listed: a stream that starts while the popup is open
    // only reports its details (name, title) once tracked.
    PwObjectTracker {
        objects: mixer.visible ? mixer.nodes : []
    }

    HyprlandFocusGrab {
        id: grab
        windows: BarPopups.barWindow ? [mixer, BarPopups.barWindow] : [mixer]
        onActiveChanged: {
            if (!active && mixer.visible) {
                mixer.closedAt = Date.now();
                mixer.visible = false;
            }
        }
    }

    Connections {
        target: BarPopups
        function onOpened(name) { if (name !== "audio") mixer.visible = false }
        function onBarPressed(pos) { if (!BarPopups.inside(mixer.anchorItem, pos)) mixer.visible = false }
    }

    onVisibleChanged: {
        if (visible) {
            BarPopups.opened("audio");
            outputPicker.open = false;
            inputPicker.open = false;
            Qt.callLater(function() {
                grab.active = true;
                keys.forceActiveFocus();
            });
        } else {
            grab.active = false;
        }
    }

    component SectionLabel: Text {
        color: "#6c7086"
        font.family: "JetBrainsMono Nerd Font"
        font.pixelSize: 10
        font.bold: true
        font.letterSpacing: 1.2
    }

    component Divider: Rectangle {
        Layout.fillWidth: true
        Layout.topMargin: 2
        Layout.bottomMargin: 2
        height: 1
        color: "#26313244"
    }

    // Current device; click to list all devices and pick the default.
    component DevicePicker: ColumnLayout {
        id: picker
        property var devices: []
        property var current: null
        property bool open: false
        signal picked(var node)

        Layout.fillWidth: true
        spacing: 2

        Rectangle {
            Layout.fillWidth: true
            Layout.preferredHeight: 32
            radius: 8
            color: currentMouse.containsMouse || picker.open ? "#313244" : "#1e1e2e"
            Behavior on color { ColorAnimation { duration: 120 } }

            Text {
                anchors.left: parent.left
                anchors.right: chevron.left
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                text: mixer.deviceName(picker.current)
                color: "#cdd6f4"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                elide: Text.ElideRight
            }

            Text {
                id: chevron
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                text: ""
                color: "#a6adc8"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 9
                rotation: picker.open ? 180 : 0
                Behavior on rotation { NumberAnimation { duration: 150 } }
            }

            MouseArea {
                id: currentMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                enabled: picker.devices.length > 1
                onClicked: picker.open = !picker.open
            }
        }

        Repeater {
            model: picker.open ? picker.devices : []

            delegate: Rectangle {
                id: deviceRow
                required property var modelData
                readonly property bool isCurrent: picker.current !== null && modelData.id === picker.current.id

                Layout.fillWidth: true
                Layout.preferredHeight: 30
                radius: 8
                color: rowMouse.containsMouse ? "#262637" : "transparent"

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    width: 14
                    text: deviceRow.isCurrent ? "" : ""
                    color: Theme.accent
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                }

                Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 30
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    text: mixer.deviceName(deviceRow.modelData)
                    color: deviceRow.isCurrent ? "#cdd6f4" : "#a6adc8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    elide: Text.ElideRight
                }

                MouseArea {
                    id: rowMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        picker.picked(deviceRow.modelData);
                        picker.open = false;
                    }
                }
            }
        }
    }

    // One app: icon, name, what it is playing, and one volume for all its streams.
    component StreamRow: ColumnLayout {
        id: stream
        required property var modelData
        readonly property var first: modelData.streams[0]

        Layout.fillWidth: true
        spacing: 2

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            Item {
                Layout.preferredWidth: 18
                Layout.preferredHeight: 18

                IconImage {
                    id: streamIcon
                    anchors.fill: parent
                    source: mixer.appIcon(stream.first)
                    visible: source !== ""
                    asynchronous: true
                }

                Text {
                    anchors.centerIn: parent
                    visible: !streamIcon.visible
                    text: ""
                    color: "#a6adc8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                }
            }

            Text {
                text: stream.modelData.name
                color: "#cdd6f4"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
                font.bold: true
            }

            Text {
                Layout.fillWidth: true
                text: mixer.groupDetail(stream.modelData)
                textFormat: Text.PlainText
                color: "#6c7086"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        AudioSlider {
            audios: stream.modelData.streams.map(n => n.audio)
            isInput: !stream.first.isSink
        }
    }

    Rectangle {
        id: card
        anchors.top: parent.top
        anchors.topMargin: 6
        width: parent.width
        height: col.implicitHeight + 28
        radius: 14
        color: "#161622"
        border.color: "#2a2a3a"
        border.width: 1
        clip: true

        Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }

        Item {
            id: keys
            focus: true
            Keys.onEscapePressed: {
                if (outputPicker.open || inputPicker.open) {
                    outputPicker.open = false;
                    inputPicker.open = false;
                } else {
                    mixer.visible = false;
                }
            }
        }

        ColumnLayout {
            id: col
            anchors.top: parent.top
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: 14
            spacing: 10

            SectionLabel { text: "OUTPUT" }

            DevicePicker {
                id: outputPicker
                devices: mixer.sinks
                current: Pipewire.defaultAudioSink
                onPicked: node => Pipewire.preferredDefaultAudioSink = node
            }

            AudioSlider {
                audio: Pipewire.defaultAudioSink ? Pipewire.defaultAudioSink.audio : null
            }

            Divider {}

            SectionLabel { text: "INPUT" }

            DevicePicker {
                id: inputPicker
                devices: mixer.sources
                current: Pipewire.defaultAudioSource
                onPicked: node => Pipewire.preferredDefaultAudioSource = node
            }

            AudioSlider {
                audio: Pipewire.defaultAudioSource ? Pipewire.defaultAudioSource.audio : null
                isInput: true
            }

            Repeater {
                model: mixer.recordingGroups
                delegate: StreamRow {}
            }

            Divider {}

            RowLayout {
                Layout.fillWidth: true

                SectionLabel { text: "APPS" }

                Item { Layout.fillWidth: true }

                Text {
                    visible: mixer.appGroups.length > 0
                    text: mixer.appGroups.length
                    color: "#6c7086"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 10
                }
            }

            Text {
                visible: mixer.appGroups.length === 0
                Layout.fillWidth: true
                text: "Nothing is playing"
                color: "#6c7086"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 12
            }

            // Scrolls once there are more than about four apps.
            Flickable {
                visible: mixer.appGroups.length > 0
                Layout.fillWidth: true
                Layout.preferredHeight: Math.min(appCol.implicitHeight, 232)
                contentHeight: appCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                ColumnLayout {
                    id: appCol
                    width: parent.width
                    spacing: 12

                    Repeater {
                        model: mixer.appGroups
                        delegate: StreamRow {}
                    }
                }
            }

            Text {
                Layout.alignment: Qt.AlignRight
                Layout.topMargin: 2
                text: "Advanced "
                color: advMouse.containsMouse ? Theme.accent : "#6c7086"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 11

                MouseArea {
                    id: advMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        mixer.visible = false;
                        mixer.openAdvanced();
                    }
                }
            }
        }
    }
}
