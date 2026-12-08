// Volume row for one or more PipeWire nodes moved together: mute button, slider, percentage.
// Drag or click the track to set the volume, scroll to change it by 2%.
import QtQuick
import QtQuick.Layouts

Item {
    id: root

    // PwNodeAudio of one node, or `audios` for several (e.g. every stream of one app).
    property var audio: null
    property var audios: []
    property bool isInput: false

    readonly property var targets: audios.length > 0 ? audios : (audio ? [audio] : [])
    readonly property bool hasTarget: targets.length > 0
    // The loudest stream's level; muted only when every stream is.
    readonly property real volume: targets.reduce((m, a) => Math.max(m, a.volume), 0)
    readonly property bool muted: hasTarget && targets.every(a => a.muted)
    readonly property real shown: Math.max(0, Math.min(1, volume))

    implicitHeight: 28
    Layout.fillWidth: true
    opacity: hasTarget ? 1 : 0.4

    function setVolume(v) {
        const vol = Math.max(0, Math.min(1, v));
        for (let i = 0; i < targets.length; i++) targets[i].volume = vol;
    }

    function toggleMute() {
        const m = !muted;
        for (let i = 0; i < targets.length; i++) targets[i].muted = m;
    }

    RowLayout {
        anchors.fill: parent
        spacing: 10

        Rectangle {
            Layout.preferredWidth: 28
            Layout.preferredHeight: 28
            radius: 8
            color: muteMouse.containsMouse ? "#313244" : "transparent"

            Text {
                anchors.centerIn: parent
                text: root.isInput ? (root.muted ? "" : "")
                                   : (root.muted || root.volume === 0 ? "" : "")
                color: root.muted ? "#f38ba8" : "#a6adc8"
                font.family: "JetBrainsMono Nerd Font"
                font.pixelSize: 13
            }

            MouseArea {
                id: muteMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.hasTarget
                cursorShape: Qt.PointingHandCursor
                onClicked: root.toggleMute()
            }
        }

        Item {
            id: track
            Layout.fillWidth: true
            Layout.preferredHeight: 28

            readonly property bool active: trackMouse.containsMouse || trackMouse.pressed

            Rectangle {
                id: groove
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: track.active ? 6 : 4
                radius: height / 2
                color: "#313244"
                Behavior on height { NumberAnimation { duration: 120 } }

                Rectangle {
                    width: Math.max(groove.height, groove.width * root.shown)
                    height: parent.height
                    radius: parent.radius
                    color: root.muted ? "#585b70" : Theme.accent
                    visible: root.shown > 0
                    Behavior on color { ColorAnimation { duration: 150 } }
                }
            }

            Rectangle {
                width: 14
                height: 14
                radius: 7
                anchors.verticalCenter: parent.verticalCenter
                x: Math.max(0, Math.min(track.width - width, track.width * root.shown - width / 2))
                color: "#ffffff"
                opacity: track.active ? 1 : 0
                scale: trackMouse.pressed ? 1.15 : 1
                Behavior on opacity { NumberAnimation { duration: 120 } }
                Behavior on scale { NumberAnimation { duration: 100 } }
            }

            MouseArea {
                id: trackMouse
                anchors.fill: parent
                hoverEnabled: true
                preventStealing: true
                enabled: root.hasTarget
                cursorShape: Qt.PointingHandCursor
                onPressed: mouse => root.setVolume(mouse.x / width)
                onPositionChanged: mouse => { if (pressed) root.setVolume(mouse.x / width) }
                onWheel: wheel => root.setVolume(root.volume + (wheel.angleDelta.y > 0 ? 0.02 : -0.02))
            }
        }

        Text {
            Layout.preferredWidth: 38
            horizontalAlignment: Text.AlignRight
            text: root.hasTarget ? Math.round(root.volume * 100) + "%" : "--"
            color: root.muted ? "#6c7086" : "#cdd6f4"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 12
        }
    }
}
