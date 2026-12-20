import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io

Item {
    id: root

    implicitWidth: toggle.implicitWidth
    implicitHeight: toggle.implicitHeight

    // ---- stats (polled only while the dropdown is open) ----
    property int memPercent: 0
    property string memUsage: "0/0 GB"
    property int cpuPercent: 0
    property real cpuTempC: 0
    property int gpuPercent: 0
    property real gpuTempC: 0

    // ---- disks ----
    // Each entry: { name, used, size, disk, parts } (disk/parts only matter for removable ones)
    property var fixedDisks: []
    property var removableDisks: []
    property bool _mountPending: true
    property string ejectMsg: ""

    property real _prevIdle: 0
    property real _prevTotal: 0
    property bool isPinned: false

    Timer {
        interval: 1000
        running: popup.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            if (!cpuProc.running) cpuProc.running = true
                if (!memProc.running) memProc.running = true
                    if (!tempProc.running) tempProc.running = true
                        if (!gpuProc.running) gpuProc.running = true
        }
    }

    Timer {
        interval: 5000
        running: popup.visible
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refreshDisks()
    }

    function refreshDisks() {
        if (!diskProc.running) diskProc.running = true
    }

    function fmtBytes(b) {
        const units = ["B", "K", "M", "G", "T", "P"]
        let i = 0
        while (b >= 1024 && i < units.length - 1) { b /= 1024; i++ }
        return (b < 10 && i > 0 ? b.toFixed(1) : Math.round(b)) + units[i]
    }

    // Block devices: usage of every mounted filesystem, and which ones sit on a hot-plug drive
    Process {
        id: diskProc
        command: ["lsblk", "-bJ", "-o", "PATH,KNAME,PKNAME,TYPE,LABEL,FSTYPE,MOUNTPOINTS,FSUSED,FSSIZE,HOTPLUG,RM"]
        stdout: StdioCollector {
            onStreamFinished: {
                let devs = []
                try { devs = JSON.parse(text).blockdevices || [] } catch (e) { return }

                const byKname = {}
                for (const d of devs) byKname[d.kname] = d
                const topOf = d => {
                    let t = d
                    while (t.pkname && byKname[t.pkname]) t = byKname[t.pkname]
                    return t
                }

                const fixed = []
                const removable = []
                const toMount = []
                const partsOnDisk = {}

                for (const d of devs) {
                    const top = topOf(d)
                    const hot = !!(top.hotplug || top.rm)
                    const mps = (d.mountpoints || []).filter(m => m)
                    const mounted = mps.length > 0 && !mps.includes("[SWAP]")

                    if (hot && mounted) {
                        (partsOnDisk[top.path] = partsOnDisk[top.path] || []).push(d.path)
                    }
                    if (hot && !mounted && d.fstype && d.fstype !== "swap" && d.fstype !== "crypto_LUKS"
                            && !d.fstype.endsWith("_member")) {
                        toMount.push(d.path)
                    }
                    if (!mounted || !d.fssize) continue
                    if (mps.every(m => m === "/boot" || m.startsWith("/boot/"))) continue

                    const name = mps.includes("/") ? "Linux"
                        : (d.label || mps[0].split("/").pop() || d.path)
                    const entry = { name: name, used: d.fsused || 0, size: d.fssize, disk: top.path }
                    if (hot) removable.push(entry); else fixed.push(entry)
                }
                for (const e of removable) e.parts = partsOnDisk[e.disk] || []

                root.fixedDisks = fixed
                root.removableDisks = removable

                if (root._mountPending) {
                    root._mountPending = false
                    if (toMount.length > 0 && !mountProc.running) {
                        mountProc.command = ["bash", "-c",
                            "for d in \"$@\"; do udisksctl mount --no-user-interaction -b \"$d\"; done", "_"].concat(toMount)
                        mountProc.running = true
                    }
                }
            }
        }
    }

    // Auto-mount: on every block device added, mount new filesystems on hot-plug drives
    Process {
        id: udevProc
        running: true
        command: ["udevadm", "monitor", "--udev", "--subsystem-match=block"]
        stdout: SplitParser {
            onRead: line => {
                if (/^UDEV\s+\[[^\]]*\]\s+add\s/.test(line)) mountDebounce.restart()
            }
        }
        onRunningChanged: if (!running) udevRestart.start()
    }
    Timer {
        id: udevRestart
        interval: 5000
        onTriggered: udevProc.running = true
    }
    Timer {
        id: mountDebounce
        interval: 1500
        onTriggered: {
            root._mountPending = true
            root.refreshDisks()
        }
    }
    Component.onCompleted: refreshDisks()

    Process {
        id: mountProc
        onExited: root.refreshDisks()
    }

    // Eject: unmount every mounted filesystem on the drive, then power it off
    Process {
        id: ejectProc
        // Prints nothing on success, the failing command's message otherwise
        stdout: StdioCollector {
            onStreamFinished: {
                root.ejectMsg = text.trim().split("\n").pop()
                if (root.ejectMsg) ejectMsgClear.restart()
                root.refreshDisks()
            }
        }
    }
    Timer {
        id: ejectMsgClear
        interval: 6000
        onTriggered: root.ejectMsg = ""
    }

    function eject(entry) {
        if (ejectProc.running) return
        ejectProc.command = ["bash", "-c",
            "disk=\"$1\"; shift; " +
            "for p in \"$@\"; do out=$(udisksctl unmount --no-user-interaction -b \"$p\" 2>&1) || { echo \"$out\"; exit 1; }; done; " +
            "out=$(udisksctl power-off --no-user-interaction -b \"$disk\" 2>&1) || { echo \"$out\"; exit 1; }",
            "_", entry.disk].concat(entry.parts)
        ejectProc.running = true
    }

    // CPU % via /proc/stat
    Process {
        id: cpuProc
        command: ["cat", "/proc/stat"]
        stdout: StdioCollector {
            onStreamFinished: {
                const fields = text.split("\n")[0].trim().split(/\s+/).slice(1).map(Number)
                const idle = fields[3] + fields[4]
                const total = fields.reduce((a, b) => a + b, 0)
                if (root._prevTotal > 0) {
                    const totalDiff = total - root._prevTotal
                    const idleDiff = idle - root._prevIdle
                    if (totalDiff > 0)
                        root.cpuPercent = Math.round(100 * (totalDiff - idleDiff) / totalDiff)
                }
                root._prevIdle = idle
                root._prevTotal = total
            }
        }
    }

    // RAM % and RAM Used / Total via free
    Process {
        id: memProc
        command: ["bash", "-c", "free -m | awk '/Mem:/ {printf \"%.0f %.2f %.2f\", $3/$2*100, $3/1024, $2/1024}'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(/\s+/)
                if (parts.length >= 3) {
                    root.memPercent = parseInt(parts[0]) || 0
                    root.memUsage = parts[1] + " / " + parts[2] + " GB"
                }
            }
        }
    }

    // CPU Temp via hwmon
    Process {
        id: tempProc
        command: [
            "bash",
            "-c",
            "for d in /sys/class/hwmon/hwmon*; do if [ -f \"$d/name\" ] && grep -qE \"coretemp|k10temp|cpu_thermal\" \"$d/name\"; then cat \"$d/temp1_input\"; break; fi; done 2>/dev/null || echo 0"
        ]
        stdout: StdioCollector {
            onStreamFinished: root.cpuTempC = (parseInt(text.trim()) || 0) / 1000
        }
    }

    // GPU % and GPU Temp (NVIDIA first, AMD sysfs fallback)
    Process {
        id: gpuProc
        command: [
            "bash",
            "-c",
            "if command -v nvidia-smi >/dev/null 2>&1; then " +
            "  nvidia-smi --query-gpu=utilization.gpu,temperature.gpu --format=csv,noheader,nounits 2>/dev/null | awk -F',' '{print $1, $2}'; " +
            "elif [ -f /sys/class/drm/card0/device/gpu_busy_percent ]; then " +
            "  busy=$(cat /sys/class/drm/card0/device/gpu_busy_percent 2>/dev/null || echo 0); " +
            "  t=$(cat /sys/class/drm/card0/device/hwmon/hwmon*/temp1_input 2>/dev/null | head -n1 || echo 0); " +
            "  echo \"$busy $((t / 1000))\"; " +
            "else " +
            "  echo \"0 0\"; " +
            "fi"
        ]
        stdout: StdioCollector {
            onStreamFinished: {
                const parts = text.trim().split(/\s+/)
                if (parts.length >= 2) {
                    root.gpuPercent = parseInt(parts[0]) || 0
                    root.gpuTempC = parseFloat(parts[1]) || 0
                }
            }
        }
    }

    // Fullscreen transparent overlay: captures clicks outside the menu
    Scope {
        PanelWindow {
            id: clickCatcher
            visible: popup.visible && !root.isPinned
            color: "transparent"
            anchors {
                top: true
                bottom: true
                left: true
                right: true
            }

            MouseArea {
                anchors.fill: parent
                onPressed: popup.visible = false
            }
        }
    }

    // ---- bar icon ----
    Rectangle {
        id: toggle
        anchors.fill: parent
        implicitWidth: toggleIcon.implicitWidth + 16
        implicitHeight: 24
        radius: 6
        color: root.isPinned ? "#45475a" : (toggleMouse.containsMouse ? "#313244" : "transparent")

        Text {
            id: toggleIcon
            anchors.centerIn: parent
            text: "\uf085"
            color: root.isPinned ? "#f38ba8" : "#cdd6f4"
            font.family: "JetBrainsMono Nerd Font"
            font.pixelSize: 14
        }

        MouseArea {
            id: toggleMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor

            onClicked: (mouse) => {
                if (mouse.button === Qt.RightButton) {
                    root.isPinned = !root.isPinned
                    popup.visible = root.isPinned
                } else if (mouse.button === Qt.LeftButton) {
                    if (root.isPinned) {
                        root.isPinned = false
                        popup.visible = false
                    } else {
                        popup.visible = !popup.visible
                    }
                }
            }
        }
    }

    // ---- dropdown ----
    PopupWindow {
        id: popup
        visible: false
        color: "transparent"

        anchor {
            item: toggle
            edges: Edges.Bottom
            gravity: Edges.Bottom
        }
        implicitWidth: 240
        implicitHeight: card.implicitHeight + 6

        // A pinned popup stays open when another bar popup opens.
        Connections {
            target: BarPopups
            function onOpened(name) { if (name !== "sysutil" && !root.isPinned) popup.visible = false }
            function onBarPressed(pos) { if (!root.isPinned && !BarPopups.inside(toggle, pos)) popup.visible = false }
        }

        onVisibleChanged: {
            if (visible) {
                BarPopups.opened("sysutil")
                root._prevTotal = 0
            }
        }

        Rectangle {
            id: card
            anchors.top: parent.top
            anchors.topMargin: 6
            width: parent.width
            implicitHeight: col.implicitHeight + 20
            radius: 12
            color: "#161622"
            border.color: root.isPinned ? "#f38ba8" : "#2a2a3a"
            border.width: 1

            MouseArea {
                anchors.fill: parent
                preventStealing: true
            }

            ColumnLayout {
                id: col
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                // Reusable row delegate
                component StatRow: RowLayout {
                    property string icon: ""
                    property string name: ""
                    property string value: "--"

                    Layout.fillWidth: true
                    spacing: 8

                    Text {
                        text: icon
                        color: "#89b4fa"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 14
                        Layout.preferredWidth: 18
                        horizontalAlignment: Text.AlignHCenter
                    }
                    Text {
                        text: name
                        color: "#a6adc8"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        Layout.fillWidth: true
                    }
                    Text {
                        text: value
                        color: "#cdd6f4"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 12
                        font.bold: true
                    }
                }

                // Reusable divider delegate
                component Divider: Rectangle {
                    Layout.fillWidth: true
                    height: 1
                    color: "#313244"
                    Layout.topMargin: 2
                    Layout.bottomMargin: 2
                }

                // ---- RAM Group ----
                StatRow { icon: "\uf0c9"; name: "RAM %"; value: root.memPercent + "%" }
                StatRow { icon: "\uf0c9"; name: "RAM"; value: root.memUsage }

                Divider {}

                // ---- CPU Group ----
                StatRow { icon: "\uf2db"; name: "CPU"; value: root.cpuPercent + "%" }
                StatRow { icon: "\uf2c8"; name: "CPU Temp"; value: Math.round(root.cpuTempC) + "\u00b0C" }

                Divider {}

                // ---- GPU Group ----
                StatRow { icon: "\uf399"; name: "GPU"; value: root.gpuPercent + "%" }
                StatRow { icon: "\uf2c8"; name: "GPU Temp"; value: Math.round(root.gpuTempC) + "\u00b0C" }

                // ---- Fan Speed Component ----
                FanSpeed {
                    Layout.fillWidth: true
                    isActive: popup.visible
                }

                // ---- Disks ----
                component DiskRow: ColumnLayout {
                    property var entry
                    property bool removable: false

                    Layout.fillWidth: true
                    spacing: 3

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8

                        Text {
                            text: removable ? "\uf287" : "\uf0a0"
                            color: "#89b4fa"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 14
                            Layout.preferredWidth: 18
                            horizontalAlignment: Text.AlignHCenter
                        }
                        Text {
                            text: entry.name
                            color: "#a6adc8"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            elide: Text.ElideRight
                            Layout.fillWidth: true
                        }
                        Text {
                            text: root.fmtBytes(Math.max(0, entry.size - entry.used)) + " free / " + root.fmtBytes(entry.size)
                            color: "#cdd6f4"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 12
                            font.bold: true
                        }
                        Rectangle {
                            visible: removable
                            implicitWidth: 20
                            implicitHeight: 18
                            radius: 4
                            color: ejectMouse.containsMouse ? "#313244" : "transparent"

                            Text {
                                anchors.centerIn: parent
                                text: "\uf052"
                                color: ejectProc.running ? "#6c7086" : "#cdd6f4"
                                font.family: "JetBrainsMono Nerd Font"
                                font.pixelSize: 11
                            }
                            MouseArea {
                                id: ejectMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.eject(entry)
                            }
                        }
                    }

                    Rectangle {
                        Layout.fillWidth: true
                        Layout.leftMargin: 26
                        implicitHeight: 6
                        radius: 3
                        color: "#313244"

                        Rectangle {
                            width: entry.size > 0 ? parent.width * Math.min(1, entry.used / entry.size) : 0
                            height: parent.height
                            radius: 3
                            color: "#89b4fa"
                        }
                    }
                }

                Divider { visible: root.fixedDisks.length > 0 }

                Repeater {
                    model: root.fixedDisks
                    DiskRow { entry: modelData }
                }

                Divider { visible: root.removableDisks.length > 0 }

                Repeater {
                    model: root.removableDisks
                    DiskRow { entry: modelData; removable: true }
                }

                Text {
                    visible: root.ejectMsg !== ""
                    text: root.ejectMsg
                    color: "#f38ba8"
                    font.family: "JetBrainsMono Nerd Font"
                    font.pixelSize: 11
                    wrapMode: Text.Wrap
                    Layout.fillWidth: true
                }
            }
        }
    }
}
