import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris
import "components"

RowLayout {
    id: root
    spacing: 8
    height: 24
    Layout.alignment: Qt.AlignVCenter

    readonly property string nerdFontFamily: "JetBrainsMono Nerd Font"

    // ---- Workspaces ----
    RowLayout {
        id: workspaceBar
        spacing: 4
        Layout.alignment: Qt.AlignVCenter

        property bool showWorkspaceIcons: true

        property int focusedWorkspaceId: {
            var workspaces = Hyprland.workspaces.values
            for (var i = 0; i < workspaces.length; i++) {
                if (workspaces[i].focused)
                    return workspaces[i].id
            }
            return 1
        }

        // Current workspace number (also toggles the workspace icons)
        Rectangle {
            Layout.preferredWidth: 18
            Layout.preferredHeight: 24
            Layout.alignment: Qt.AlignVCenter
            radius: 4

            color: wsNumberMouseArea.containsMouse ? "#33ffffff" : "transparent"

            Text {
                anchors.fill: parent
                text: workspaceBar.focusedWorkspaceId
                color: Theme.iconColor

                font.family: root.nerdFontFamily
                font.bold: true
                font.pixelSize: 16
                horizontalAlignment: Text.AlignHCenter
                verticalAlignment: Text.AlignVCenter
            }

            MouseArea {
                id: wsNumberMouseArea
                anchors.fill: parent
                hoverEnabled: true
                onClicked: workspaceBar.showWorkspaceIcons = !workspaceBar.showWorkspaceIcons
            }
        }

        // Workspace icons + Toggle
        RowLayout {
            id: workspaceControls
            spacing: 4
            Layout.alignment: Qt.AlignVCenter

            // Toggle Button
            Rectangle {
                id: toggleRect
                Layout.preferredWidth: 12
                Layout.preferredHeight: 24
                Layout.alignment: Qt.AlignVCenter
                radius: 4

                color: toggleMouseArea.containsMouse ? "#33ffffff" : "transparent"

                Text {
                    anchors.centerIn: parent
                    text: workspaceBar.showWorkspaceIcons ? "\u276e" : "\u276f"
                    color: Theme.iconColor
                    font.family: root.nerdFontFamily
                    font.pixelSize: 20
                }

                MouseArea {
                    id: toggleMouseArea
                    anchors.fill: parent
                    hoverEnabled: true
                    onClicked: workspaceBar.showWorkspaceIcons = !workspaceBar.showWorkspaceIcons
                }
            }

            // Animated workspace icons
            Item {
                id: workspaceIconsContainer
                Layout.preferredHeight: 24
                Layout.preferredWidth: workspaceBar.showWorkspaceIcons ? workspaceIcons.implicitWidth : 0
                Layout.alignment: Qt.AlignVCenter
                clip: true

                Behavior on Layout.preferredWidth {
                    NumberAnimation {
                        duration: 500
                        easing.type: Easing.InOutQuad
                    }
                }

                RowLayout {
                    id: workspaceIcons
                    spacing: 2
                    Layout.preferredHeight: 24

                    Repeater {
                        model: Hyprland.workspaces.values

                        Rectangle {
                            id: wsDelegate
                            required property var modelData

                            readonly property bool hasWindows: modelData.toplevels && modelData.toplevels.values.length > 0
                            property bool isHovered: false

                            Layout.preferredWidth: 20
                            Layout.preferredHeight: 24
                            Layout.alignment: Qt.AlignVCenter
                            radius: 4

                            color: modelData.focused
                            ? "#64727D"
                            : (wsDelegate.isHovered ? "#33ffffff" : "transparent")

                            Text {
                                anchors.centerIn: parent
                                text: {
                                    var icons = {
                                        1: "", 2: "", 3: "", 4: "", 5: "",
                                        6: "", 7: "", 8: "", 9: "", 10: ""
                                    }
                                    return icons[wsDelegate.modelData.id] || "$"
                                }
                                color: Theme.iconColor
                                font.family: root.nerdFontFamily
                                font.pixelSize: 16
                            }

                            // Active/occupied underline indicator
                            Rectangle {
                                anchors.bottom: parent.bottom
                                anchors.horizontalCenter: parent.horizontalCenter
                                anchors.bottomMargin: 2
                                width: parent.width * 0.7
                                height: 1
                                radius: 1
                                color: "#FFFFFF"
                                visible: wsDelegate.hasWindows
                            }

                            MouseArea {
                                id: wsMouseArea
                                anchors.fill: parent
                                hoverEnabled: true

                                onEntered: wsDelegate.isHovered = true
                                onExited: wsDelegate.isHovered = false

                                onClicked: {
                                    if (Hyprland.usingLua) {
                                        Hyprland.dispatch("hl.dsp.focus({ workspace = " + wsDelegate.modelData.id + " })")
                                    } else {
                                        Hyprland.dispatch("workspace " + wsDelegate.modelData.id)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Media (MPRIS) ----
    // Track metadata is set by the media source (e.g. any website playing audio),
    // so it is always rendered as plain text, never as rich text/HTML.
    Text {
        id: mediaText
        Layout.alignment: Qt.AlignVCenter

        readonly property var activePlayer: Mpris.players.values.find(p => p.isPlaying) ?? null

        function clean(s) {
            return String(s ?? "").replace(/\s+/g, " ").trim()
        }

        readonly property string playerOutput: {
            if (!activePlayer) return ""
            const title = clean(activePlayer.trackTitle)
            const artist = clean(activePlayer.trackArtist)
            const line = artist && title ? artist + " - " + title : (title || artist)
            return line ? "󰝚  " + line : ""
        }

        visible: playerOutput !== ""
        text: playerOutput
        textFormat: Text.PlainText
        color: Theme.iconColor
        font.pixelSize: 16
        elide: Text.ElideRight
        Layout.preferredWidth: Math.min(implicitWidth, 200)

        MouseArea {
            id: mediaHover
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.NoButton
        }

        PopupWindow {
            id: mediaTip
            anchor.item: mediaText
            anchor.edges: Edges.Bottom | Edges.Left
            anchor.gravity: Edges.Bottom | Edges.Right
            anchor.rect.x: 0
            anchor.rect.y: mediaText.height + 4
            implicitWidth: mediaTipLabel.implicitWidth + 16
            implicitHeight: mediaTipLabel.implicitHeight + 12
            color: "transparent"
            visible: mediaHover.containsMouse && mediaText.playerOutput !== ""

            Rectangle {
                anchors.fill: parent
                radius: 8
                color: "#cc1a1a1a"
                border.color: "#22ffffff"
                border.width: 1

                Text {
                    id: mediaTipLabel
                    anchors.left: parent.left
                    anchors.leftMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    text: mediaText.playerOutput
                    textFormat: Text.PlainText
                    color: "#ffffff"
                    font.pixelSize: 11
                }
            }
        }
    }

    // ---- Cava-style visualizer ----
    RowLayout {
        id: mediaSection
        spacing: 6
        Layout.preferredHeight: 30
        Layout.alignment: Qt.AlignVCenter

        Text {
            id: cavaText
            Layout.preferredWidth: 10 * 10
            Layout.preferredHeight: 24
            Layout.alignment: Qt.AlignVCenter

            color: Theme.iconColor
            font.family: root.nerdFontFamily
            font.pixelSize: 16
            font.letterSpacing: 3
            horizontalAlignment: Text.AlignLeft
            verticalAlignment: Text.AlignVCenter
            text: cavaOutput + " "

            property string cavaOutput: "⣀⣀⣀⣀⣀⣀⣀⣀⣀⣀"

            Process {
                id: cavaProc
                command: [
                    "cava",
                    "-p",
                    Quickshell.env("HOME") + "/.config/quickshell/modules/bar/cava/cava_config"
                ]
                running: true

                stdout: SplitParser {
                    onRead: function(line) {
                        var parts = line
                        .split(";")
                        .filter(function(s) { return s.length > 0 })

                        var glyphs = ["⣀", "⣀", "⣀", "⣤", "⣤", "⣶", "⣶", "⣿", "⣿"]
                        var output = ""

                        for (var i = 0; i < Math.min(parts.length, 10); i++) {
                            var value = parseInt(parts[i])
                            if (isNaN(value)) value = 0
                                value = Math.max(0, Math.min(8, value))
                                output += glyphs[value]
                        }

                        while (output.length < 10) {
                            output += "⣀"
                        }

                        cavaText.cavaOutput = output
                    }
                }
            }
        }
    }
}
