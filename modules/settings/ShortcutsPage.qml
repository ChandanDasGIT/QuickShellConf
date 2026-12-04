// Shortcuts page: click a shortcut, press the new combo, and it is saved to
// quickshell-binds.lua and Hyprland is reloaded. While recording, Hyprland is switched to
// an empty submap so combos it already uses reach this window instead.
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts

Item {
    id: page

    property QtObject theme

    property string recordingId: ""
    property var liveMods: []
    property string messageId: ""
    property string message: ""

    onVisibleChanged: {
        if (visible) ShellSettings.refreshHyprBinds();
        else cancelRecording();
    }

    Connections {
        target: ShellSettings
        function onRecordingChanged() {
            if (!ShellSettings.recording) {
                page.recordingId = "";
                page.liveMods = [];
            }
        }
    }

    function startRecording(actionId) {
        message = "";
        messageId = "";
        liveMods = [];
        recordingId = actionId;
        ShellSettings.refreshHyprBinds();
        ShellSettings.startRecording();
        capture.forceActiveFocus();
    }

    function cancelRecording() {
        recordingId = "";
        liveMods = [];
        ShellSettings.stopRecording();
    }

    function modsOf(event) {
        const m = [];
        if (event.modifiers & Qt.MetaModifier) m.push("SUPER");
        if (event.modifiers & Qt.ControlModifier) m.push("CTRL");
        if (event.modifiers & Qt.AltModifier) m.push("ALT");
        if (event.modifiers & Qt.ShiftModifier) m.push("SHIFT");
        return m;
    }

    function isModifierKey(k) {
        return k === Qt.Key_Meta || k === Qt.Key_Super_L || k === Qt.Key_Super_R
            || k === Qt.Key_Control || k === Qt.Key_Shift || k === Qt.Key_Alt
            || k === Qt.Key_AltGr || k === Qt.Key_Hyper_L || k === Qt.Key_Hyper_R;
    }

    // Hyprland (xkb) key name for a key event. Keys without a known name fall back to
    // their keycode ("code:NN"), which Hyprland also accepts.
    function keyName(event) {
        const k = event.key;
        if (k >= Qt.Key_A && k <= Qt.Key_Z) return String.fromCharCode(k);
        if (k >= Qt.Key_0 && k <= Qt.Key_9) return String.fromCharCode(k);
        if (k >= Qt.Key_F1 && k <= Qt.Key_F24) return "F" + (k - Qt.Key_F1 + 1);
        const named = {};
        named[Qt.Key_Space] = "Space";
        named[Qt.Key_Tab] = "TAB";
        named[Qt.Key_Backtab] = "TAB";
        named[Qt.Key_Return] = "Return";
        named[Qt.Key_Enter] = "KP_Enter";
        named[Qt.Key_Backspace] = "BackSpace";
        named[Qt.Key_Delete] = "Delete";
        named[Qt.Key_Insert] = "Insert";
        named[Qt.Key_Home] = "Home";
        named[Qt.Key_End] = "End";
        named[Qt.Key_PageUp] = "Prior";
        named[Qt.Key_PageDown] = "Next";
        named[Qt.Key_Left] = "Left";
        named[Qt.Key_Right] = "Right";
        named[Qt.Key_Up] = "Up";
        named[Qt.Key_Down] = "Down";
        named[Qt.Key_Print] = "Print";
        named[Qt.Key_Escape] = "Escape";
        named[Qt.Key_Comma] = "comma";
        named[Qt.Key_Period] = "period";
        named[Qt.Key_Slash] = "slash";
        named[Qt.Key_Semicolon] = "semicolon";
        named[Qt.Key_Apostrophe] = "apostrophe";
        named[Qt.Key_BracketLeft] = "bracketleft";
        named[Qt.Key_BracketRight] = "bracketright";
        named[Qt.Key_Backslash] = "backslash";
        named[Qt.Key_Minus] = "minus";
        named[Qt.Key_Equal] = "equal";
        named[Qt.Key_QuoteLeft] = "grave";
        if (named[k] !== undefined) return named[k];
        if (event.nativeScanCode > 0) return "code:" + event.nativeScanCode;
        return "";
    }

    function handleKey(event) {
        if (recordingId === "") return;
        event.accepted = true;
        if (isModifierKey(event.key)) {
            liveMods = modsOf(event);
            return;
        }
        const mods = modsOf(event);
        if (event.key === Qt.Key_Escape && mods.length === 0) {
            cancelRecording();
            return;
        }
        const key = keyName(event);
        const actionId = recordingId;
        cancelRecording();
        messageId = actionId;
        if (key === "") {
            message = "That key can't be used for a shortcut.";
            return;
        }
        const bind = { mods: mods, key: key };
        const conflict = ShellSettings.conflictFor(actionId, bind);
        if (conflict !== "") {
            message = ShellSettings.comboText(bind) + ": " + conflict + " Pick another combo.";
            return;
        }
        ShellSettings.setBind(actionId, bind);
        message = ShellSettings.bindsInstalled ? "Saved and applied." : "Saved. It will work once install.sh has been run.";
    }

    Item {
        id: capture
        focus: page.recordingId !== ""
        Keys.onPressed: event => page.handleKey(event)
        Keys.onReleased: event => {
            if (page.recordingId !== "" && page.isModifierKey(event.key)) {
                page.liveMods = page.modsOf(event);
                event.accepted = true;
            }
        }
    }

    component ActionButton: Rectangle {
        id: button
        property string label: ""
        signal activated()

        width: buttonText.implicitWidth + 24
        height: 32
        radius: 8
        color: buttonMouse.containsMouse ? page.theme.hover : page.theme.card
        border.width: 1
        border.color: page.theme.border

        Text {
            id: buttonText
            anchors.centerIn: parent
            text: button.label
            color: page.theme.text
            font.pixelSize: 13
        }

        MouseArea {
            id: buttonMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.activated()
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 16

        ColumnLayout {
            spacing: 4

            Text {
                text: "Shortcuts"
                color: page.theme.text
                font.pixelSize: 20
                font.bold: true
            }

            Text {
                Layout.fillWidth: true
                text: "Click a shortcut, then press the new key combo. Esc cancels."
                color: page.theme.subText
                font.pixelSize: 13
                wrapMode: Text.Wrap
            }
        }

        Rectangle {
            visible: !ShellSettings.bindsInstalled
            Layout.fillWidth: true
            implicitHeight: bannerText.implicitHeight + 20
            radius: 8
            color: "#26f9e2af"
            border.width: 1
            border.color: page.theme.warning

            Text {
                id: bannerText
                anchors.fill: parent
                anchors.margins: 10
                text: "These shortcuts aren't connected to Hyprland yet. Run ./install.sh in ~/.config/quickshell once."
                color: page.theme.warning
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }
        }

        ListView {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 8
            boundsBehavior: Flickable.StopAtBounds
            model: ShellSettings.actionList
            ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool recording: page.recordingId === modelData.id
                readonly property bool showMessage: page.messageId === modelData.id && page.message !== ""

                width: ListView.view.width
                height: showMessage ? 76 : 56
                radius: 10
                color: page.theme.card
                border.width: 1
                border.color: recording ? page.theme.accent : page.theme.border

                Text {
                    anchors.left: parent.left
                    anchors.leftMargin: 16
                    y: 18
                    text: row.modelData.name
                    color: page.theme.text
                    font.pixelSize: 14
                }

                Rectangle {
                    id: comboBox
                    anchors.right: parent.right
                    anchors.rightMargin: 12
                    y: 10
                    width: 230
                    height: 36
                    radius: 8
                    color: row.recording ? "#3389b4fa" : (comboMouse.containsMouse ? page.theme.hover : "#33000000")
                    border.width: 1
                    border.color: row.recording ? page.theme.accent : page.theme.border

                    Text {
                        anchors.centerIn: parent
                        text: row.recording
                            ? (page.liveMods.length > 0
                                ? ShellSettings.comboText({ mods: page.liveMods, key: "…" })
                                : "Press keys…")
                            : ShellSettings.comboText(ShellSettings.bindFor(row.modelData.id))
                        color: row.recording ? page.theme.accent : page.theme.text
                        font.pixelSize: 13
                        font.bold: !row.recording
                    }

                    MouseArea {
                        id: comboMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (row.recording) page.cancelRecording();
                            else page.startRecording(row.modelData.id);
                        }
                    }
                }

                Text {
                    visible: row.showMessage
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    y: 52
                    text: page.message
                    color: page.message.startsWith("Saved") ? page.theme.subText : page.theme.danger
                    font.pixelSize: 12
                    elide: Text.ElideRight
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true

            Text {
                Layout.fillWidth: true
                text: "Stuck while recording? Super + Esc gives Hyprland its keys back."
                color: page.theme.subText
                font.pixelSize: 12
                wrapMode: Text.Wrap
            }

            ActionButton {
                label: "Reset to defaults"
                onActivated: {
                    page.cancelRecording();
                    ShellSettings.resetBinds();
                    page.messageId = "";
                    page.message = "";
                }
            }
        }
    }
}
