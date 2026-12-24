// Brightness of the screen the bar is on: a laptop's own screen through its kernel backlight
// (set via systemd-logind, no root needed), any other monitor over DDC/CI (ddcutil).
import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root

    property string screenName: ""
    readonly property bool available: maximum > 0
    property real level: 0          // 0..1, follows the slider at once

    // While true, a laptop backlight is re-read every second to follow the brightness keys.
    property bool live: false

    readonly property bool internal: /^(eDP|LVDS|DSI)/.test(screenName)
    property string backlightDir: "/sys/class/backlight"
    property string backlight: ""   // backlight device name, laptop screens only
    property string bus: ""         // I2C bus number, DDC/CI monitors only
    readonly property bool found: backlight !== "" || bus !== ""
    property int maximum: 0         // the monitor's own scale, usually 100
    property int wanted: -1         // raw value still to be sent, -1 when none

    // PureXP (blur reduction) on the ViewSonic XG2431: the monitor ignores brightness changes
    // while it is on. Other monitors may use this register for something else.
    readonly property string pureXpCode: "e8"
    readonly property int pureXpOnMode: 5       // 0 = off, 1-5 = the monitor's PureXP modes
    property bool hasPureXp: false
    property bool pureXpOn: false
    property int pureXpWanted: -1               // mode still to be sent, -1 when none
    readonly property bool pureXpBusy: pureXpWanted >= 0 || pureXpProc.running
    readonly property bool busy: detectProc.running || readProc.running || setProc.running || pureXpProc.running

    function refresh() {
        if (screenName === "" || busy) return;
        if (!found) detectProc.running = true;
        else readProc.running = true;
    }

    function setLevel(v) {
        if (!available || pureXpOn) return;
        level = Math.max(0, Math.min(1, v));
        wanted = Math.round(level * maximum);
        send();
    }

    function togglePureXp() {
        if (!hasPureXp || pureXpBusy) return;
        pureXpWanted = pureXpOn ? 0 : pureXpOnMode;
        send();
    }

    // One command at a time: values that arrive meanwhile collapse into the newest one.
    function send() {
        if (!found || busy) return;
        if (pureXpWanted >= 0) {
            pureXpProc.mode = pureXpWanted;
            pureXpProc.running = true;
            pureXpWanted = -1;
            return;
        }
        if (wanted < 0) return;
        setProc.value = wanted;
        wanted = -1;
        setProc.running = true;
    }

    Timer {
        interval: 1000
        running: root.live && root.backlight !== ""
        repeat: true
        onTriggered: root.refresh()
    }

    onScreenNameChanged: {
        bus = "";
        backlight = "";
        maximum = 0;
        wanted = -1;
        hasPureXp = false;
        pureXpOn = false;
        pureXpWanted = -1;
        Qt.callLater(refresh);
    }

    Process {
        id: detectProc
        // Laptop: the backlight's name, best kind first. Monitor: I2C bus number, then model name.
        command: root.internal
            ? ["bash", "-c",
                "for t in firmware platform raw; do for d in \"$1\"/*; do " +
                "[ \"$(cat \"$d/type\" 2>/dev/null)\" = \"$t\" ] && { basename \"$d\"; exit; }; done; done; exit 0",
                "_", root.backlightDir]
            : ["bash", "-c",
                "command -v ddcutil >/dev/null || exit 0; ddcutil detect --brief 2>/dev/null | awk -v want=\"$1\" '" +
                "/I2C bus:/ { bus = $NF; sub(/.*i2c-/, \"\", bus) } " +
                "/DRM connector:/ { c = $NF; sub(/^card[0-9]+-/, \"\", c); found = (c == want); if (found) print bus } " +
                "/Monitor:/ { if (found) { split($0, m, \":\"); print m[3]; exit } }'",
                "_", root.screenName]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                if (root.internal) {
                    root.backlight = lines[0].trim();
                } else {
                    root.bus = lines[0].trim();
                    root.hasPureXp = (lines[1] || "").trim() === "XG2431";
                }
                if (root.found) Qt.callLater(root.refresh);
            }
        }
    }

    Process {
        id: readProc
        command: root.backlight !== ""
            ? ["cat", root.backlightDir + "/" + root.backlight + "/brightness",
                root.backlightDir + "/" + root.backlight + "/max_brightness"]
            : ["ddcutil", "--bus", root.bus, "getvcp", "10"]
                .concat(root.hasPureXp ? [root.pureXpCode] : [], ["--brief"])
        // Backlight: "<current>\n<maximum>". Monitor:
        // "VCP 10 C <current> <maximum>" and "VCP E8 CNC x00 x05 x00 x<mode>"
        stdout: StdioCollector { id: readOut }
        stderr: StdioCollector {}
        onExited: code => {
            const m = root.backlight !== "" ? /^(\d+)\s+(\d+)/.exec(readOut.text)
                : /^VCP 10 C (\d+) (\d+)/m.exec(readOut.text);
            const px = /^VCP E8 CNC x\w\w x\w\w x\w\w x(\w\w)/m.exec(readOut.text);
            if (px) root.pureXpOn = parseInt(px[1], 16) > 0;
            if (m && Number(m[2]) > 0) {
                root.maximum = Number(m[2]);
                if (root.wanted < 0) root.level = Number(m[1]) / root.maximum;
                Qt.callLater(root.send);
            } else {
                root.bus = "";      // look the screen up again next time
                root.backlight = "";
                root.maximum = 0;
                root.wanted = -1;
                root.pureXpWanted = -1;
            }
        }
    }

    // Verified by ddcutil; the state shown is then read back from the monitor.
    Process {
        id: pureXpProc
        property int mode: 0
        command: ["ddcutil", "--bus", root.bus, "setvcp", root.pureXpCode, String(mode)]
        stderr: StdioCollector {}
        // Later: `running` is still true inside onExited.
        onExited: Qt.callLater(root.refresh)
    }

    Process {
        id: setProc
        property int value: 0
        command: root.backlight !== ""
            ? ["busctl", "--system", "call", "org.freedesktop.login1", "/org/freedesktop/login1/session/auto",
                "org.freedesktop.login1.Session", "SetBrightness", "ssu", "backlight", root.backlight, String(value)]
            : ["ddcutil", "--bus", root.bus, "--noverify", "setvcp", "10", String(value)]
        stderr: StdioCollector {}
        onExited: Qt.callLater(root.send)
    }
}
