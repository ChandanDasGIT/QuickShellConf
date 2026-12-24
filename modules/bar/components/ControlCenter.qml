// Bar button (live network, Bluetooth and volume icons) and the panel it opens: tiles and
// sliders on the main page, and one page each for network, Bluetooth, volume, stats and tray.
// Button: scroll changes the volume, right click mutes.
// Network / Bluetooth tiles: left click turns the radio on/off, right click opens the page.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.Pipewire

Item {
    id: root

    implicitWidth: button.implicitWidth
    implicitHeight: button.implicitHeight

    readonly property string iconFont: "JetBrainsMono Nerd Font"

    property bool open: false
    // 0 = rolled up under the bar, 1 = fully open.
    property real reveal: open ? 1 : 0
    Behavior on reveal { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

    readonly property bool shown: open || reveal > 0
    onShownChanged: if (!shown) page = "main"

    onOpenChanged: {
        if (open) {
            panel.anchor.updateAnchor();
            BarPopups.opened("controlcenter");
            brightness.refresh();
            Qt.callLater(function() { grab.active = root.open });
        } else {
            tray.closeMenu();
            grab.active = false;
        }
    }

    property string page: "main"
    readonly property var pageTitles: ({
        network: "Network", bluetooth: "Bluetooth", volume: "Volume", stats: "Stats", tray: "Tray"
    })

    readonly property var sinkAudio: Pipewire.defaultAudioSink?.audio ?? null
    readonly property real vol: sinkAudio?.volume ?? 0
    readonly property bool muted: sinkAudio?.muted ?? false
    readonly property string volIcon: muted || vol === 0 ? "\uf6a9"
        : vol > 0.66 ? "\uf028" : vol > 0.33 ? "\uf027" : "\uf026"

    function setVolume(v) { if (sinkAudio) sinkAudio.volume = Math.max(0, Math.min(1, v)) }
    function toggleMute() { if (sinkAudio) sinkAudio.muted = !sinkAudio.muted }
    function close() { open = false }

    PwObjectTracker {
        objects: Pipewire.defaultAudioSink ? [Pipewire.defaultAudioSink] : []
    }

    Process {
        id: pavucontrolProc
        command: ["pavucontrol"]
    }

    Brightness {
        id: brightness
        screenName: BarPopups.barWindow?.screen?.name ?? ""
        live: root.shown
    }

    Notes { id: notes }

    // ================= BAR BUTTON =================
    Rectangle {
        id: button
        anchors.fill: parent
        implicitWidth: buttonRow.implicitWidth + 20
        implicitHeight: 24
        radius: height / 2
        color: buttonMouse.containsMouse || root.open ? "#33ffffff" : "#1affffff"

        RowLayout {
            id: buttonRow
            anchors.centerIn: parent
            spacing: 6

            Text {
                text: network.barIcon
                color: network.barColor
                font.family: root.iconFont
                font.pixelSize: 16
            }
            Text {
                text: bluetooth.barIcon
                color: bluetooth.barColor
                font.family: root.iconFont
                font.pixelSize: 16
            }
            Text {
                text: root.volIcon
                color: Theme.iconColor
                font.family: root.iconFont
                font.pixelSize: 14
            }
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) root.toggleMute();
                else root.open = !root.open;
            }
            onWheel: wheel => root.setVolume(root.vol + (wheel.angleDelta.y > 0 ? 0.02 : -0.02))
        }
    }

    // ================= PARTS =================
    // Large tile: round icon, name, current state.
    component RadioTile: Rectangle {
        id: tile
        property string icon: ""
        property string name: ""
        property string status: ""
        property bool on: false
        property bool busy: false
        signal toggled()
        signal detailsRequested()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 60
        radius: 10
        color: tileMouse.containsMouse ? "#313244" : "#1e1e2e"

        Rectangle {
            id: badge
            anchors.left: parent.left
            anchors.leftMargin: 10
            anchors.verticalCenter: parent.verticalCenter
            width: 36
            height: 36
            radius: 18
            color: tile.on ? Theme.accent : "#45475a"
            opacity: tile.busy ? 0.5 : 1

            Text {
                anchors.centerIn: parent
                text: tile.icon
                color: tile.on ? "#11111b" : "#cdd6f4"
                font.family: root.iconFont
                font.pixelSize: 16
            }
        }

        ColumnLayout {
            anchors.left: badge.right
            anchors.right: parent.right
            anchors.leftMargin: 10
            anchors.rightMargin: 8
            anchors.verticalCenter: parent.verticalCenter
            spacing: 2

            Text {
                Layout.fillWidth: true
                text: tile.name
                color: "#cdd6f4"
                font.family: root.iconFont
                font.pixelSize: 12
                font.bold: true
                elide: Text.ElideRight
            }
            Text {
                Layout.fillWidth: true
                text: tile.status
                textFormat: Text.PlainText
                color: "#a6adc8"
                font.family: root.iconFont
                font.pixelSize: 11
                elide: Text.ElideRight
            }
        }

        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                if (mouse.button === Qt.RightButton) tile.detailsRequested();
                else if (!tile.busy) tile.toggled();
            }
        }
    }

    component SmallTile: Rectangle {
        id: small
        property string icon: ""
        property string name: ""
        property bool on: false
        property bool busy: false
        signal clicked()

        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: 56
        radius: 10
        color: on ? (smallMouse.containsMouse ? "#b4befe" : Theme.accent)
            : smallMouse.containsMouse ? "#313244" : "#1e1e2e"
        opacity: busy ? 0.5 : 1

        ColumnLayout {
            anchors.centerIn: parent
            spacing: 5

            Text {
                Layout.alignment: Qt.AlignHCenter
                text: small.icon
                color: small.on ? "#11111b" : "#cdd6f4"
                font.family: root.iconFont
                font.pixelSize: 16
            }
            Text {
                Layout.alignment: Qt.AlignHCenter
                text: small.name
                color: small.on ? "#11111b" : "#a6adc8"
                font.family: root.iconFont
                font.pixelSize: 10
            }
        }

        MouseArea {
            id: smallMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: small.clicked()
        }
    }

    // Same look as AudioSlider; the icon is a button of its own.
    component SliderRow: RowLayout {
        id: slider
        property string icon: ""
        property color iconColor: "#a6adc8"
        property color fillColor: Theme.accent
        property real value: 0
        property string label: Math.round(value * 100) + "%"
        property bool iconClickable: false
        signal moved(real value)
        signal iconClicked()
        signal iconRightClicked()

        readonly property real shown: Math.max(0, Math.min(1, value))

        Layout.fillWidth: true
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            radius: 8
            color: iconMouse.containsMouse ? "#313244" : "transparent"

            Text {
                anchors.centerIn: parent
                text: slider.icon
                color: slider.iconColor
                font.family: root.iconFont
                font.pixelSize: 13
            }
            MouseArea {
                id: iconMouse
                anchors.fill: parent
                enabled: slider.iconClickable
                hoverEnabled: true
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: mouse => {
                    if (mouse.button === Qt.RightButton) slider.iconRightClicked();
                    else slider.iconClicked();
                }
            }
        }

        Item {
            id: track
            Layout.fillWidth: true
            Layout.preferredHeight: 28

            readonly property bool hot: trackMouse.containsMouse || trackMouse.pressed

            Rectangle {
                id: groove
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: track.hot ? 6 : 4
                radius: height / 2
                color: "#313244"
                Behavior on height { NumberAnimation { duration: 120 } }

                Rectangle {
                    width: Math.max(groove.height, groove.width * slider.shown)
                    height: parent.height
                    radius: parent.radius
                    color: slider.fillColor
                    visible: slider.shown > 0
                }
            }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(track.width - width, track.width * slider.shown - width / 2))
                color: "#ffffff"
                opacity: track.hot ? 1 : 0
                scale: trackMouse.pressed ? 1.15 : 1
                Behavior on opacity { NumberAnimation { duration: 120 } }
                Behavior on scale { NumberAnimation { duration: 100 } }
            }

            MouseArea {
                id: trackMouse
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => slider.moved(mouse.x / width)
                onPositionChanged: mouse => { if (pressed) slider.moved(mouse.x / width) }
                onWheel: wheel => slider.moved(slider.value + (wheel.angleDelta.y > 0 ? 0.02 : -0.02))
            }
        }

        Text {
            Layout.preferredWidth: 38
            horizontalAlignment: Text.AlignRight
            text: slider.label
            color: "#cdd6f4"
            font.family: root.iconFont
            font.pixelSize: 12
        }
    }

    // ================= PANEL =================
    PopupWindow {
        id: panel
        // Always mapped, empty and click-through while closed: creating the window on each
        // click, and the compositor's fade-in for it, delayed the opening.
        visible: true
        color: "transparent"

        anchor {
            item: button
            edges: Edges.Bottom
            gravity: Edges.Bottom
        }
        implicitWidth: 340
        // Fixed while the card animates inside it; grows only for a page taller than this.
        implicitHeight: Math.max(600, card.fullHeight + 6)
        mask: Region { item: card }

        HyprlandFocusGrab {
            id: grab
            windows: BarPopups.barWindow ? [panel, tray.menuWindow, BarPopups.barWindow] : [panel, tray.menuWindow]
            onActiveChanged: { if (!active) root.close() }
        }

        Connections {
            target: BarPopups
            function onOpened(name) { if (name !== "controlcenter") root.close() }
            function onBarPressed(pos) { if (!BarPopups.inside(button, pos)) root.close() }
        }

        Rectangle {
            id: card
            readonly property real fullHeight: content.implicitHeight + 28
            property real pageHeight: fullHeight

            anchors.top: parent.top
            anchors.topMargin: 6
            width: parent.width
            height: pageHeight * root.reveal
            clip: true
            radius: 12
            color: "#161622"
            border.color: "#2a2a3a"
            border.width: 1

            Behavior on pageHeight {
                enabled: root.shown
                NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
            }

            // A press on an empty part of the card closes a tray app's menu.
            MouseArea {
                anchors.fill: parent
                onPressed: tray.closeMenu()
            }

            ColumnLayout {
                id: content
                anchors.top: parent.top
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.margins: 14
                spacing: 10

                // ---- page header ----
                RowLayout {
                    visible: root.page !== "main"
                    Layout.fillWidth: true
                    spacing: 8

                    Rectangle {
                        Layout.preferredWidth: 28
                        Layout.preferredHeight: 28
                        radius: 8
                        color: backMouse.containsMouse ? "#313244" : "transparent"

                        Text {
                            anchors.centerIn: parent
                            text: "\uf060"
                            color: "#cdd6f4"
                            font.family: root.iconFont
                            font.pixelSize: 13
                        }
                        MouseArea {
                            id: backMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.page = "main"
                        }
                    }
                    Text {
                        Layout.fillWidth: true
                        text: root.pageTitles[root.page] ?? ""
                        color: "#cdd6f4"
                        font.family: root.iconFont
                        font.pixelSize: 13
                        font.bold: true
                    }
                }

                // ---- main page ----
                ColumnLayout {
                    visible: root.page === "main"
                    Layout.fillWidth: true
                    spacing: 10

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        RadioTile {
                            icon: network.barIcon
                            name: "Network"
                            status: network.netName
                            on: network.wifiEnabled
                            busy: network.wifiBusy
                            onToggled: network.toggleWifi()
                            onDetailsRequested: root.page = "network"
                        }
                        RadioTile {
                            icon: bluetooth.barIcon
                            name: "Bluetooth"
                            status: !bluetooth.adapter ? "No adapter"
                                : bluetooth.btConnected ? bluetooth.btDeviceName
                                : bluetooth.btPowered ? "On" : "Off"
                            on: bluetooth.btPowered
                            busy: bluetooth.btBusy
                            onToggled: bluetooth.togglePower()
                            onDetailsRequested: root.page = "bluetooth"
                        }
                    }

                    SliderRow {
                        icon: root.volIcon
                        iconColor: root.muted ? "#f38ba8" : "#a6adc8"
                        fillColor: root.muted ? "#585b70" : Theme.accent
                        value: root.vol
                        label: root.sinkAudio ? Math.round(root.vol * 100) + "%" : "--"
                        opacity: root.sinkAudio ? 1 : 0.4
                        iconClickable: true
                        onMoved: value => root.setVolume(value)
                        onIconClicked: root.page = "volume"
                        onIconRightClicked: root.toggleMute()
                    }

                    SliderRow {
                        visible: brightness.available
                        enabled: !brightness.pureXpOn
                        opacity: enabled ? 1 : 0.4
                        icon: "\uf185"
                        value: brightness.level
                        onMoved: value => brightness.setLevel(value)
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        SmallTile {
                            icon: "\uf11c"
                            name: "Keyboard"
                            onClicked: {
                                root.close();
                                Quickshell.execDetached(["qs", "ipc", "call", "virtualKeyboard", "toggle"]);
                            }
                        }
                        SmallTile {
                            icon: "\uf0ca"
                            name: "To-do"
                            onClicked: {
                                root.close();
                                notes.toggle();
                            }
                        }
                        SmallTile {
                            icon: "\uf085"
                            name: "Stats"
                            onClicked: root.page = "stats"
                        }
                        SmallTile {
                            icon: "\u25BC"
                            name: "Tray"
                            onClicked: root.page = "tray"
                        }
                        SmallTile {
                            visible: brightness.available && brightness.hasPureXp
                            icon: "\uf06e"
                            name: "PureXP"
                            on: brightness.pureXpOn
                            busy: brightness.pureXpBusy
                            onClicked: brightness.togglePureXp()
                        }
                    }
                }

                // ---- detail pages ----
                Network {
                    id: network
                    visible: root.page === "network"
                    active: root.shown && root.page === "network"
                    Layout.fillWidth: true
                }
                Bluetooth {
                    id: bluetooth
                    visible: root.page === "bluetooth"
                    active: root.shown && root.page === "bluetooth"
                    Layout.fillWidth: true
                }
                AudioMixer {
                    id: mixer
                    visible: root.page === "volume"
                    active: root.shown && root.page === "volume"
                    Layout.fillWidth: true
                    onCloseRequested: root.close()
                    onOpenAdvanced: {
                        root.close();
                        pavucontrolProc.running = true;
                    }
                }
                SysUtil {
                    id: stats
                    visible: root.page === "stats"
                    active: root.shown && root.page === "stats"
                    Layout.fillWidth: true
                }
                Tray {
                    id: tray
                    visible: root.page === "tray"
                    active: root.shown && root.page === "tray"
                    panelWindow: panel
                    Layout.fillWidth: true
                    onCloseRequested: root.close()
                }
            }
        }
    }
}
