//@ pragma UseQApplication
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import Quickshell.Services.SystemTray
import Quickshell.DBusMenu
import "../wallpaper"
import "../workspace"
import "components"

Item {
    id: rightBar
    implicitHeight: 26
    implicitWidth: row.implicitWidth

    readonly property string nerdFontFamily: "JetBrainsMono Nerd Font"

    // ---- reusable pill/segment building block ------------------------
    component Segment: Rectangle {
        id: seg
        property string icon: ""
        property string label: ""
        property string tooltip: ""
        property int iconSize: 14
        signal clicked()
        signal rightClicked()

        color: mouseArea.containsMouse ? "#33ffffff" : "transparent"
        radius: 4
        implicitHeight: 24
        implicitWidth: content.implicitWidth + 12
        z: mouseArea.containsMouse ? 100 : 0 // keep the bubble above neighboring segments

        RowLayout {
            id: content
            anchors.centerIn: parent
            spacing: 4
            Text {
                text: seg.icon
                visible: seg.icon.length > 0
                color: Theme.iconColor
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: seg.iconSize
            }
            Text {
                text: seg.label
                visible: seg.label.length > 0
                color: Theme.iconColor
                font.pixelSize: 16
                // Noto Sans digits sit ~1px lower than Nerd Font icons; lift to match
                transform: Translate { y: -1 }
            }
        }

        MouseArea {
            id: mouseArea
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) seg.rightClicked()
                    else seg.clicked()
            }
        }

        // ---- quiet hover bubble ----
        PopupWindow {
            id: tipBubble
            anchor.item: seg
            anchor.edges: Edges.Bottom | Edges.Left
            anchor.gravity: Edges.Bottom | Edges.Right
            anchor.rect.x: 0
            anchor.rect.y: seg.height + 4
            implicitWidth: tipLabel.implicitWidth + 20
            implicitHeight: tipLabel.implicitHeight + 12
            color: "transparent"
            visible: mouseArea.containsMouse && seg.tooltip.length > 0

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: "#cc1a1a1a"
                border.color: "#22ffffff"
                border.width: 1

                Text {
                    id: tipLabel
                    anchors.centerIn: parent
                    text: seg.tooltip
                    color: "#ffffff"
                    font.pixelSize: 11
                    horizontalAlignment: Text.AlignHCenter
                }
            }
        }
    }

    RowLayout {
        id: row
        anchors.fill: parent
        spacing: 4

        // ================= NetSpeedMeter =====================
        NetSpeedMeter{}
        // ================= Workspace Swapper =====================
        Segment {
            icon: "\uf00a"   // grid-style glyph, swap for whatever you prefer
            tooltip: "Swap/Move Workspace"
            onClicked: WorkspacePicker.toggle()
        }

        // ================= wallpaper change ==================
        Segment {
            icon: "\uf03e"
            tooltip: "Left Click: Next Wallpaper\nRight Click: Prev Wallpaper"
            onClicked: Wallpaper.next()
            onRightClicked: Wallpaper.prev()
        }

        // ================= control panel: network, bluetooth, volume, brightness, keyboard, to-do, stats, tray =======
        ControlCenter {}

        // ================= battery ===================

        Segment {
            id: batterySegment
            property var device: UPower.displayDevice
            property int capacity: Math.round((device?.percentage ?? 0) * 100)
            property bool charging: device?.state === UPowerDeviceState.Charging
            property bool plugged: device?.state === UPowerDeviceState.PendingCharge || charging

            icon: charging ? "\uf0e7"
            : capacity <= 15 ? "\uf244"
            : capacity <= 30 ? "\uf243"
            : capacity <= 60 ? "\uf242"
            : capacity <= 90 ? "\uf241"
            : "\uf240"

            label: device ? capacity + "%" : "--"

            tooltip: {
                if (!device) return "No battery detected"
                    var status = charging ? "Charging" : (plugged ? "Plugged in" : "Discharging")
                    var timeLeft = charging ? device.timeToFull : device.timeToEmpty
                    var timeStr = timeLeft > 0
                    ? Math.floor(timeLeft / 3600) + "h " + Math.floor((timeLeft % 3600) / 60) + "m"
                    : "calculating..."
                    return status + "\n" + (charging ? "Time to full: " : "Time remaining: ") + timeStr
            }
        }


        // ================= custom/power ==============================
        Segment {
            id: powerSeg
            icon: "\u23fb"
            onClicked: powerMenu.visible = !powerMenu.visible
        }

        PopupWindow {
            id: powerMenu
            anchor.item: powerSeg
            anchor.edges: Edges.Bottom | Edges.Right
            anchor.gravity: Edges.Bottom | Edges.Left
            anchor.rect.x: powerSeg.width
            anchor.rect.y: powerSeg.height + 6
            implicitWidth: 145
            implicitHeight: menuCol.implicitHeight + 16
            color: "transparent"
            visible: false

            Connections {
                target: BarPopups
                function onOpened(name) { if (name !== "power") powerMenu.visible = false }
                function onBarPressed(pos) { if (!BarPopups.inside(powerSeg, pos)) powerMenu.visible = false }
            }

            HyprlandFocusGrab {
                id: grab
                windows: BarPopups.barWindow ? [powerMenu, BarPopups.barWindow] : [powerMenu]
                onActiveChanged: {
                    if (!active) {
                        powerMenu.visible = false;
                    }
                }
            }

            onVisibleChanged: {
                if (visible) {
                    BarPopups.opened("power");
                    Qt.callLater(function() { grab.active = true; });
                } else {
                    grab.active = false;
                }
            }

            // Minimalist Black & White / Frosted Glass card
            Rectangle {
                anchors.fill: parent
                color: "#e60d0d0d"       // Deep matte obsidian/black (90% opacity)
                radius: 10
                border.width: 1
                border.color: "#38ffffff" // Subtle frosted white edge

                ColumnLayout {
                    id: menuCol
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 3

                    Segment {
                        Layout.fillWidth: true
                        label: "Shutdown"
                        onClicked: {
                            Quickshell.execDetached(["systemctl", "poweroff"]);
                            powerMenu.visible = false;
                        }
                    }

                    Segment {
                        Layout.fillWidth: true
                        label: "Reboot"
                        onClicked: {
                            Quickshell.execDetached(["systemctl", "reboot"]);
                            powerMenu.visible = false;
                        }
                    }

                    Segment {
                        Layout.fillWidth: true
                        label: "Suspend"
                        onClicked: {
                            Quickshell.execDetached(["systemctl", "suspend"]);
                            powerMenu.visible = false;
                        }
                    }

                    Segment {
                        Layout.fillWidth: true
                        label: "Hibernate"
                        onClicked: {
                            Quickshell.execDetached(["systemctl", "hibernate"]);
                            powerMenu.visible = false;
                        }
                    }

                    Segment {
                        Layout.fillWidth: true
                        label: "ScreenOff"
                        onClicked: {
                            powerMenu.visible = false;
                            // short delay so the click/mouse movement doesn't instantly wake the screen
                            Quickshell.execDetached(["sh", "-c", "sleep 1 && hyprctl dispatch 'hl.dsp.dpms({ action = \"off\" })'"]);
                        }
                    }
                }
            }
        }
    }
}
