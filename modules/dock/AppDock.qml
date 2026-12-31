// macOS-style dock: pinned apps, pinned files, running apps that are not pinned, All Apps,
// then tray apps.
// Each app is a DockAppIcon; the All Apps icon is AllAppsButton; each tray app is a DockTrayIcon.
// Hidden until the mouse rests on the bottom screen edge (or Super+Tab via IPC "dock").
// Right-click an app for its menu (DockMenu). Files and folders dropped on the dock are pinned
// too, saved as full paths after the app ids. Pins live in $XDG_STATE_HOME/quickshell/dock-pinned.json
// (default ~/.local/state).
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets
import Quickshell.Services.SystemTray

PanelWindow {
    id: dock

    readonly property int iconSize: 48
    readonly property int maxIconSize: 80
    readonly property int iconGap: 6
    readonly property int separatorWidth: 9
    readonly property int pad: 8
    readonly property int edgeGap: 6
    readonly property int minDockWidth: 160
    readonly property real magnifyRange: 2.5 * (iconSize + iconGap)
    readonly property int revealDelay: 150
    readonly property int hideDelay: 400

    readonly property string pinDir: (Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")) + "/quickshell"
    readonly property string pinPath: pinDir + "/dock-pinned.json"

    property var pinned: []
    property bool forcedOpen: false
    property bool hoverOpen: false
    // True while the mouse is over a window-preview popup (a separate surface from the dock).
    property bool popupHover: false
    // True while an app's right-click menu is open; the dock stays shown.
    property bool menuOpen: false
    // True while files are dragged over the dock from another app.
    readonly property bool fileDrag: fileDrop.containsDrag
    // Set after a window is closed from a thumbnail: the dock stays shown until the mouse
    // comes back onto it (and then hides normally) or holdTimer runs out.
    property bool holdOpen: false

    // Dragging an icon: dragOrder is the live pin order shown while dragging (null otherwise);
    // it becomes the real pin order on drop.
    property string dragKey: ""
    property var dragOrder: null
    property real dragPointerRowX: 0
    // Files dragged in from another app: the pin order with them in it (null otherwise).
    property var dropOrder: null
    property var dropFiles: []
    readonly property var shownPins: dragOrder || dropOrder || pinned
    // Icons appearing during startup don't animate in.
    property bool animateChanges: false
    readonly property bool revealed: forcedOpen || hoverOpen
    readonly property bool mouseInside: hover.hovered

    readonly property real magnify: contentRoot.magnify

    readonly property var appKeys: {
        const keys = shownPins.slice();
        const list = Hyprland.toplevels.values;
        for (let i = 0; i < list.length; i++) {
            if (!onNormalWorkspace(list[i])) continue;
            const k = keyFor(list[i]);
            if (k && keys.indexOf(k) === -1) keys.push(k);
        }
        return keys;
    }

    // Layout of the un-magnified row: apps, separator (only when there are apps), All Apps.
    readonly property int separatorBlock: appKeys.length > 0 ? separatorWidth + iconGap : 0
    // Lines between pinned apps, pinned files and running apps that aren't pinned, each drawn
    // by the first icon after it.
    readonly property int pinnedAppCount: shownPins.filter(k => !isFileKey(k)).length
    readonly property var separatorsAt: {
        const at = [];
        if (pinnedAppCount > 0 && shownPins.length > pinnedAppCount) at.push(pinnedAppCount);
        if (shownPins.length > 0 && appKeys.length > shownPins.length) at.push(shownPins.length);
        return at;
    }
    readonly property int pinSeparatorBlock: separatorsAt.length * (separatorWidth + iconGap)
    readonly property int fileGroupStart: pinnedAppCount * (iconSize + iconGap) + (pinnedAppCount > 0 ? separatorWidth + iconGap : 0)
    readonly property real allAppsCentre: appKeys.length * (iconSize + iconGap) + pinSeparatorBlock + separatorBlock + iconSize / 2
    // Tray apps after All Apps, behind their own separator.
    readonly property int trayBlock: trayApps.length > 0 ? 2 * iconGap + separatorWidth + trayApps.length * (iconSize + iconGap) - iconGap : 0
    readonly property real firstTrayCentre: allAppsCentre + iconSize + 2 * iconGap + separatorWidth
    readonly property int baseRowWidth: appKeys.length * (iconSize + iconGap) + pinSeparatorBlock + separatorBlock + iconSize + trayBlock
    readonly property int baseDockWidth: Math.max(minDockWidth, baseRowWidth + 2 * pad)
    readonly property int dockHeight: iconSize + 2 * pad
    // cursor x in the un-magnified row's coordinates, so icon centres stay fixed while sizes change
    readonly property real liveMouseBaseX: hover.point.position.x - (width - baseRowWidth) / 2
    property real lastMouseBaseX: 0
    onLiveMouseBaseXChanged: if (mouseInside) lastMouseBaseX = liveMouseBaseX
    // While the mouse is on a preview popup the icons keep the sizes they had when it left the dock.
    readonly property real mouseBaseX: mouseInside ? liveMouseBaseX : lastMouseBaseX

    anchors.bottom: true
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "quickshell-dock"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    implicitWidth: baseDockWidth + 4 * (maxIconSize - iconSize) + 2 * pad
    implicitHeight: edgeGap + dockHeight + (maxIconSize - iconSize) + 8

    mask: Region { item: dock.revealed ? hitArea : triggerStrip }

    readonly property QtObject theme: QtObject {
        readonly property color background: "#d91a1a2e"
        readonly property color popupBackground: "#f2181825"
        readonly property color border: "#26cdd6f4"
        readonly property color accent: "#89b4fa"
        readonly property color dot: "#a6adc8"
        readonly property color text: "#cdd6f4"
        readonly property color hover: "#5545475a"
        readonly property color divider: "#40ffffff"
        readonly property color closeIdle: "#cc1e1e2e"
        readonly property color closeHover: "#e64553"
    }

    // Reading the app list makes callers look again once it has loaded or changed;
    // byId and heuristicLookup alone don't.
    function entryFor(appId) {
        if (!appId || DesktopEntries.applications.values.length === 0) return null;
        return DesktopEntries.byId(appId) || DesktopEntries.heuristicLookup(appId) || null;
    }

    function keyFor(toplevel) {
        const appId = toplevel.wayland ? toplevel.wayland.appId : "";
        const entry = entryFor(appId);
        return entry ? entry.id : appId;
    }

    function windowsFor(key) {
        return Hyprland.toplevels.values.filter(t => onNormalWorkspace(t) && keyFor(t) === key);
    }

    // Special workspaces have negative ids.
    function onNormalWorkspace(t) {
        return t.wayland != null && t.workspace != null && t.workspace.id >= 0;
    }

    // Tray items left out, matched against id / title / tooltip (lowercase).
    readonly property var trayHiddenPatterns: [
        "nm-applet",
        "blueman",
        "bluetooth",
        "xwaylandvideobridge",
        "wayland to x"
    ]

    readonly property var trayApps: SystemTray.items.values.filter(item => {
        const hay = ((item.id || "") + " " + (item.title || "") + " " + (item.tooltipTitle || "")).toLowerCase();
        return !trayHiddenPatterns.some(p => hay.indexOf(p) >= 0);
    })

    function trayNorm(s) {
        return (s || "").toLowerCase().replace(/[^a-z0-9]/g, "");
    }

    // The app's own icon, matched by name; tray images are often only 22-24 px. An exact name
    // wins, then the longest name the tray name starts with ("discord_status_icon_1").
    // Falls back to the tray image.
    function trayIconFor(item) {
        const keys = [item.id, item.title, item.tooltipTitle].map(trayNorm).filter(k => k.length >= 3);
        const apps = DesktopEntries.applications.values;
        let best = null;
        let bestScore = 0;
        for (let i = 0; i < apps.length; i++) {
            const names = [apps[i].id, apps[i].id.split(".").pop(), apps[i].name].map(trayNorm);
            for (const name of names) {
                const score = keys.indexOf(name) !== -1 ? 1000
                    : (name.length >= 4 && keys.some(k => k.startsWith(name))) ? name.length : 0;
                if (score > bestScore) {
                    best = apps[i];
                    bestScore = score;
                }
            }
        }
        return (best && best.icon && Quickshell.iconPath(best.icon, true)) || item.icon;
    }

    // A window of this tray app on any workspace, matched by name against its window class.
    function trayWindowFor(item) {
        const keys = [item.id, item.title, item.tooltipTitle].map(trayNorm).filter(k => k.length >= 3);
        const wins = Hyprland.toplevels.values;
        for (let i = 0; i < wins.length; i++) {
            const w = wins[i];
            if (w.wayland == null) continue;
            const o = w.lastIpcObject || {};
            const names = [w.wayland.appId, o.class, o.initialClass].map(trayNorm).filter(n => n.length > 0);
            for (let k = 0; k < keys.length; k++) {
                for (let n = 0; n < names.length; n++) {
                    if (names[n].indexOf(keys[k]) >= 0 || keys[k].indexOf(names[n]) >= 0) return w;
                }
            }
        }
        return null;
    }

    function falloff(d) {
        if (d >= magnifyRange) return 0;
        const c = Math.cos(Math.PI / 2 * d / magnifyRange);
        return c * c;
    }

    function iconPathFor(entry, appId) {
        const candidates = [];
        if (entry && entry.icon) candidates.push(entry.icon);
        if (appId) {
            candidates.push(appId, appId.toLowerCase());
            if (appId.indexOf(".") !== -1) {
                const tail = appId.split(".").pop();
                candidates.push(tail, tail.toLowerCase());
            }
        }
        for (let i = 0; i < candidates.length; i++) {
            const path = Quickshell.iconPath(candidates[i], true);
            if (path.length > 0) return path;
        }
        return Quickshell.iconPath("application-x-executable", true) || Quickshell.iconPath("image-missing", true);
    }

    function focusWindow(t) {
        const addr = "0x" + t.address;
        if (Hyprland.usingLua) {
            Hyprland.dispatch("hl.dsp.focus({ window = \"address:" + addr + "\" })");
        } else {
            Hyprland.dispatch("focuswindow address:" + addr);
        }
    }

    // Not running: launch. Running: focus it, or cycle to its next window if already focused.
    function activateApp(entry, windows) {
        if (windows.length === 0) {
            if (entry) entry.execute();
            return;
        }
        const i = windows.findIndex(w => w.activated);
        focusWindow(windows[(i + 1) % windows.length]);
    }

    // Force-kills the processes that own these windows. The pids are looked up fresh,
    // because lastIpcObject can be out of date.
    function killWindows(windows) {
        if (killLookup.running) return;
        killLookup.addresses = windows.map(w => "0x" + w.address);
        killLookup.running = true;
    }

    Process {
        id: killLookup
        property var addresses: []
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                let clients = [];
                try {
                    clients = JSON.parse(text);
                } catch (e) {
                    console.warn("AppDock: cannot read the window list: " + e);
                    return;
                }
                const pids = clients.filter(c => killLookup.addresses.indexOf(c.address) !== -1 && c.pid > 1)
                    .map(c => String(c.pid));
                if (pids.length > 0) Quickshell.execDetached(["kill", "-KILL"].concat([...new Set(pids)]));
            }
        }
    }

    function startDrag(key) {
        dragKey = key;
        dragOrder = pinned.slice();
    }

    // baseX: pointer x in the un-magnified row. A pinned app or file moves within its own group;
    // an unpinned app joins it when dropped left of the middle of the slot after the last pin.
    function updateDrag(baseX) {
        if (dragKey === "") return;
        const slot = iconSize + iconGap;
        const isFile = isFileKey(dragKey);
        const others = pinned.filter(k => k !== dragKey && isFileKey(k) === isFile);
        const otherGroup = pinned.filter(k => isFileKey(k) !== isFile);
        const groupX = isFile ? baseX - fileGroupStart : baseX;
        const wasPinned = pinned.indexOf(dragKey) !== -1;
        const inGroup = wasPinned || baseX < (others.length + 0.5) * slot;
        const order = others.slice();
        if (inGroup) {
            const idx = Math.max(0, Math.min(others.length, Math.floor(groupX / slot)));
            order.splice(idx, 0, dragKey);
        }
        const all = grouped(order.concat(otherGroup));
        if (JSON.stringify(all) !== JSON.stringify(dragOrder)) dragOrder = all;
    }

    function endDrag() {
        if (dragKey === "") return;
        const order = dragOrder;
        dragKey = "";
        dragOrder = null;
        if (order !== null && JSON.stringify(order) !== JSON.stringify(pinned)) {
            pinned = order;
            mkdirProc.running = true;
        }
        if (hoverOpen && !mouseInside && !popupHover && !menuOpen) hideTimer.restart();
    }

    function isFileKey(key) {
        return key.startsWith("/");
    }

    function filePaths(urls) {
        return Array.from(urls).map(u => String(u)).filter(u => u.startsWith("file:///"))
            .map(u => decodeURIComponent(u.slice(7)).replace(/(.)\/+$/, "$1"));
    }

    // Pinned apps first, then pinned files and folders.
    function grouped(keys) {
        return keys.filter(k => !isFileKey(k)).concat(keys.filter(isFileKey));
    }

    // Files dragged over the dock: shows them in the file group, centred on the pointer.
    // fromCentre: pointer x from the middle of the dock, which stays put as the dock grows.
    function previewDrop(paths, fromCentre) {
        const added = [...new Set(paths)];
        const others = pinned.filter(k => added.indexOf(k) === -1);
        const files = others.filter(isFileKey);
        // Put at the end first, so the sizes used below already include the new icons.
        if (dropFiles.length === 0) {
            dropOrder = others.concat(added);
            dropFiles = added;
        }
        const x = fromCentre + baseRowWidth / 2 - fileGroupStart;
        const at = Math.max(0, Math.min(files.length, Math.floor(x / (iconSize + iconGap) - (added.length - 1) / 2)));
        files.splice(at, 0, ...added);
        const order = others.filter(k => !isFileKey(k)).concat(files);
        if (JSON.stringify(order) !== JSON.stringify(dropOrder)) dropOrder = order;
    }

    function endDrop(pin) {
        if (dropOrder !== null && pin) {
            pinned = dropOrder;
            mkdirProc.running = true;
        }
        dropOrder = null;
        dropFiles = [];
    }

    function togglePin(key) {
        const p = pinned.slice();
        const i = p.indexOf(key);
        if (i === -1) p.push(key); else p.splice(i, 1);
        pinned = grouped(p);
        mkdirProc.running = true;
    }

    function hideNow() {
        forcedOpen = false;
        hoverOpen = false;
        holdOpen = false;
    }

    function holdAfterClose() {
        holdOpen = true;
        hideTimer.stop();
        holdTimer.restart();
    }

    onMouseInsideChanged: {
        if (mouseInside) {
            hideTimer.stop();
            holdOpen = false;
            holdTimer.stop();
            if (!revealed) revealTimer.restart();
        } else {
            revealTimer.stop();
            if (hoverOpen && !popupHover && !menuOpen) hideTimer.restart();
        }
    }

    onPopupHoverChanged: {
        if (popupHover) hideTimer.stop();
        else if (hoverOpen && !mouseInside && !menuOpen) hideTimer.restart();
    }

    onMenuOpenChanged: {
        if (menuOpen) hideTimer.stop();
        else if (hoverOpen && !mouseInside && !popupHover) hideTimer.restart();
    }

    onFileDragChanged: {
        if (fileDrag) {
            hideTimer.stop();
            if (!revealed) revealTimer.restart();
        } else {
            if (!mouseInside) revealTimer.stop();
            if (hoverOpen && !mouseInside && !popupHover && !menuOpen) hideTimer.restart();
        }
    }

    Timer {
        id: revealTimer
        interval: dock.revealDelay
        onTriggered: if (dock.mouseInside || dock.fileDrag) dock.hoverOpen = true
    }

    Timer {
        id: hideTimer
        interval: dock.hideDelay
        onTriggered: if (!dock.mouseInside && !dock.fileDrag && !dock.popupHover && !dock.menuOpen && !dock.holdOpen && dock.dragKey === "") dock.hoverOpen = false
    }

    Timer {
        id: holdTimer
        interval: 3000
        onTriggered: {
            dock.holdOpen = false;
            if (dock.hoverOpen && !dock.mouseInside && !dock.fileDrag && !dock.popupHover && !dock.menuOpen) hideTimer.restart();
        }
    }

    Timer {
        running: true
        interval: 1500
        onTriggered: dock.animateChanges = true
    }

    FileView {
        id: pinFile
        path: dock.pinPath
        printErrors: false
        onLoaded: {
            const raw = text().trim();
            if (raw === "") { dock.pinned = []; return; }
            try {
                const v = JSON.parse(raw);
                dock.pinned = Array.isArray(v) ? dock.grouped(v.filter(k => typeof k === "string" && k !== "")) : [];
            } catch (e) {
                console.warn("AppDock: cannot parse " + path + ": " + e);
            }
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("AppDock: cannot read " + path + " (error " + error + ")");
        }
    }

    // Saves the pins once the state folder exists.
    Process {
        id: mkdirProc
        command: ["mkdir", "-p", dock.pinDir]
        onExited: pinFile.setText(JSON.stringify(dock.pinned, null, 2) + "\n")
    }

    AllApps {
        id: allApps
        pinned: dock.pinned
        grabWith: [dock]
        stateDir: dock.pinDir
        onPinToggled: appId => dock.togglePin(appId)
    }

    IpcHandler {
        target: "dock"

        function toggle(): void {
            if (dock.revealed) dock.hideNow(); else dock.forcedOpen = true;
        }

        function show(): void {
            dock.forcedOpen = true;
        }

        function hide(): void {
            dock.hideNow();
        }
    }

    Item {
        id: contentRoot
        anchors.fill: parent

        property real magnify: ((dock.mouseInside || dock.popupHover || dock.menuOpen) && dock.revealed) ? 1 : 0
        Behavior on magnify { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }

        HoverHandler { id: hover }

        // Always answers "copy", so the app the files come from never moves them.
        DropArea {
            id: fileDrop
            anchors.fill: parent
            onEntered: drag => {
                const paths = dock.filePaths(drag.urls);
                if (paths.length === 0) {
                    drag.accepted = false;
                    return;
                }
                drag.accept(Qt.CopyAction);
                dock.previewDrop(paths, drag.x - width / 2);
            }
            onPositionChanged: drag => {
                drag.accept(Qt.CopyAction);
                dock.previewDrop(dock.dropFiles, drag.x - width / 2);
            }
            onExited: dock.endDrop(false)
            onDropped: drop => {
                drop.accept(Qt.CopyAction);
                dock.previewDrop(dock.dropFiles, drop.x - width / 2);
                dock.endDrop(true);
            }
        }

        // Input area while the dock is shown: the dock, the gap below it, and the
        // room above it that magnified icons grow into while hovered.
        Item {
            id: hitArea
            x: dockBg.x
            width: dockBg.width
            height: dock.edgeGap + dock.dockHeight + ((dock.mouseInside || dock.popupHover || dock.menuOpen) ? dock.maxIconSize - dock.iconSize : 0)
            anchors.bottom: parent.bottom
        }

        // Input area while hidden: a thin strip on the screen edge.
        Item {
            id: triggerStrip
            width: dock.baseDockWidth
            height: 2
            anchors.bottom: parent.bottom
            anchors.horizontalCenter: parent.horizontalCenter
        }

        Item {
            id: slider
            anchors.fill: parent

            property real offset: dock.revealed ? 0 : dock.dockHeight + dock.edgeGap + 4
            Behavior on offset { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            transform: Translate { y: slider.offset }

            Rectangle {
                id: dockBg
                anchors.bottom: parent.bottom
                anchors.bottomMargin: dock.edgeGap
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.max(dock.minDockWidth, iconRow.width + 2 * dock.pad)
                height: dock.dockHeight
                radius: 18
                color: theme.background
                border.width: 1
                border.color: theme.border

                layer.enabled: true
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#80000000"
                    shadowBlur: 0.6
                    shadowVerticalOffset: 4
                    shadowOpacity: 0.5
                }
            }

            Row {
                id: iconRow
                anchors.bottom: dockBg.bottom
                anchors.bottomMargin: dock.pad
                anchors.horizontalCenter: dockBg.horizontalCenter
                spacing: dock.iconGap

                // Child components have their own `dock` property, so `dock: dock` there would bind to itself.
                readonly property var dockWindow: dock
                readonly property var allAppsWindow: allApps

                Repeater {
                    model: ScriptModel { values: dock.appKeys }

                    delegate: DockAppIcon { dock: iconRow.dockWindow }
                }

                // Separator between the apps and All Apps.
                Item {
                    visible: dock.appKeys.length > 0
                    width: dock.separatorWidth
                    height: dock.maxIconSize

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: dock.iconSize * 0.125
                        width: 1
                        height: dock.iconSize * 0.75
                        color: theme.divider
                    }
                }

                AllAppsButton {
                    dock: iconRow.dockWindow
                    allApps: iconRow.allAppsWindow
                }

                // Separator between All Apps and the tray apps.
                Item {
                    visible: dock.trayApps.length > 0
                    width: dock.separatorWidth
                    height: dock.maxIconSize

                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: dock.iconSize * 0.125
                        width: 1
                        height: dock.iconSize * 0.75
                        color: theme.divider
                    }
                }

                Repeater {
                    model: ScriptModel { values: dock.trayApps }

                    delegate: DockTrayIcon { dock: iconRow.dockWindow }
                }
            }
        }
    }
}
