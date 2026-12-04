pragma Singleton
// Shared settings for the Shell Settings app: which components run, and the Hyprland
// shortcuts for each Quickshell action.
//   Settings:  $XDG_STATE_HOME/quickshell/shell-settings.json   (default ~/.local/state)
//   Shortcuts: $XDG_CONFIG_HOME/hypr/quickshell-binds.lua       (loaded by hyprland.lua via install.sh)
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    readonly property string stateDir: (Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")) + "/quickshell"
    readonly property string settingsPath: stateDir + "/shell-settings.json"
    readonly property string hyprDir: (Quickshell.env("XDG_CONFIG_HOME") || (home + "/.config")) + "/hypr"
    readonly property string bindsPath: hyprDir + "/quickshell-binds.lua"
    readonly property string hyprConfigPath: hyprDir + "/hyprland.lua"
    readonly property string recordSubmap: "quickshell-record"

    // canDisable: false = a shared singleton that can't be unloaded while Quickshell runs.
    readonly property var componentList: [
        { id: "dock", name: "Dock", canDisable: true,
          description: "App dock at the bottom of the screen, with All Apps." },
        { id: "bar", name: "Bar", canDisable: true,
          description: "Top bar: workspaces, media, clock, network, system stats, tray, Notes." },
        { id: "applauncher", name: "App launcher", canDisable: true,
          description: "Search and launch apps." },
        { id: "notifications", name: "Notifications", canDisable: true,
          description: "Notification daemon. When off, no notifications are shown." },
        { id: "fileSearch", name: "File search", canDisable: true,
          description: "Search files in your home folder and mounted drives." },
        { id: "wallpaperSelector", name: "Wallpaper selector", canDisable: true,
          description: "Card carousel for picking a wallpaper." },
        { id: "virtualKeyboard", name: "Virtual keyboard", canDisable: true,
          description: "On-screen keyboard (needs the ydotool daemon)." },
        { id: "wallpaper", name: "Wallpaper", canDisable: false,
          description: "Put wallpapers in ~/Pictures/Wallpapers/. Each sub-folder is a theme. JPG, JPEG, PNG and WebP are used." },
        { id: "workspaces", name: "Workspace picker", canDisable: false,
          description: "Grid of workspaces with a window shelf." }
    ]

    readonly property var actionList: [
        { id: "dock", name: "Show / hide dock", target: "dock" },
        { id: "applauncher", name: "App launcher", target: "applauncher" },
        { id: "notifications", name: "Notification centre", target: "notifications" },
        { id: "workspaces", name: "Workspace picker", target: "workspaces" },
        { id: "fileSearch", name: "File search", target: "fileSearch" },
        { id: "wallpaperSelector", name: "Wallpaper selector", target: "wallpaperSelector" },
        { id: "notes", name: "Notes (part of the Bar)", target: "notes" }
    ]

    readonly property var defaultBinds: ({
        dock: { mods: ["SUPER"], key: "TAB" },
        applauncher: { mods: ["SUPER"], key: "Space" },
        notifications: { mods: ["SUPER"], key: "N" },
        workspaces: { mods: ["SUPER"], key: "W" },
        fileSearch: { mods: ["CTRL", "SHIFT"], key: "Space" },
        wallpaperSelector: { mods: ["CTRL", "SHIFT"], key: "W" },
        notes: { mods: ["SUPER"], key: "X" }
    })

    property var components: ({})
    property var binds: JSON.parse(JSON.stringify(defaultBinds))

    // True when hyprland.lua loads quickshell-binds.lua (install.sh adds that line).
    readonly property bool bindsInstalled: /^\s*require\(\s*["']quickshell-binds["']\s*\)/m.test(hyprConfig.loadedText)

    // Hyprland binds as [{ modmask, key }], refreshed by refreshHyprBinds().
    property var hyprBinds: []
    property bool recording: false

    function isEnabled(id) {
        return components[id] !== false;
    }

    function setEnabled(id, on) {
        const c = Object.assign({}, components);
        c[id] = on;
        components = c;
        saveSettings();
    }

    function bindFor(actionId) {
        return binds[actionId] || null;
    }

    function comboText(bind) {
        if (!bind || !bind.key) return "Not set";
        const names = { SUPER: "Super", CTRL: "Ctrl", ALT: "Alt", SHIFT: "Shift" };
        return bind.mods.map(m => names[m] || m).concat([bind.key]).join(" + ");
    }

    function comboEquals(a, b) {
        if (!a || !b || !a.key || !b.key) return false;
        return a.key.toLowerCase() === b.key.toLowerCase()
            && a.mods.slice().sort().join("+") === b.mods.slice().sort().join("+");
    }

    function modmaskOf(mods) {
        const bits = { SHIFT: 1, CTRL: 4, ALT: 8, SUPER: 64 };
        return mods.reduce((m, x) => m | (bits[x] || 0), 0);
    }

    // Returns a description of what already uses this combo, or "" if it is free.
    function conflictFor(actionId, bind) {
        for (let i = 0; i < actionList.length; i++) {
            const a = actionList[i];
            if (a.id !== actionId && comboEquals(binds[a.id], bind)) return "Already used by \"" + a.name + "\".";
        }
        const ours = actionList.some(a => comboEquals(binds[a.id], bind));
        if (ours) return "";
        const mask = modmaskOf(bind.mods);
        const key = bind.key.toLowerCase();
        const used = hyprBinds.some(b => b.submap === "" && b.modmask === mask && String(b.key).toLowerCase() === key);
        return used ? "Already bound elsewhere in your Hyprland config." : "";
    }

    function setBind(actionId, bind) {
        const b = Object.assign({}, binds);
        b[actionId] = bind;
        binds = b;
        saveSettings();
        writeBinds();
    }

    function resetBinds() {
        binds = JSON.parse(JSON.stringify(defaultBinds));
        saveSettings();
        writeBinds();
    }

    function bindsLua() {
        const lines = [
            "-- Generated by Shell Settings (Quickshell). Changes here are overwritten.",
            "-- Load it from hyprland.lua with:  require(\"quickshell-binds\")",
            ""
        ];
        for (let i = 0; i < actionList.length; i++) {
            const a = actionList[i];
            const b = binds[a.id];
            if (!b || !b.key) continue;
            const combo = b.mods.concat([b.key]).join(" + ");
            lines.push("hl.bind(\"" + combo + "\", hl.dsp.exec_cmd(\"qs ipc call " + a.target + " toggle\"))");
        }
        lines.push("");
        lines.push("-- Empty submap Shell Settings switches to while recording a shortcut, so the keys reach it.");
        lines.push("-- Super + Escape always leaves it.");
        lines.push("hl.define_submap(\"" + recordSubmap + "\", function()");
        lines.push("    hl.bind(\"SUPER + Escape\", hl.dsp.submap(\"reset\"))");
        lines.push("end)");
        return lines.join("\n") + "\n";
    }

    function saveSettings() {
        settingsDirProc.running = true;
    }

    function writeBinds() {
        hyprDirProc.running = true;
    }

    function refreshHyprBinds() {
        bindsProc.running = true;
    }

    function startRecording() {
        if (recording) return;
        recording = true;
        if (bindsInstalled) dispatchSubmap(recordSubmap);
        recordTimeout.restart();
    }

    function stopRecording() {
        if (!recording) return;
        recording = false;
        recordTimeout.stop();
        if (bindsInstalled) dispatchSubmap("reset");
    }

    function dispatchSubmap(name) {
        if (Hyprland.usingLua) Hyprland.dispatch("hl.dsp.submap(\"" + name + "\")");
        else Hyprland.dispatch("submap " + name);
    }

    Timer {
        id: recordTimeout
        interval: 10000
        onTriggered: root.stopRecording()
    }

    FileView {
        id: settingsFile
        path: root.settingsPath
        blockLoading: true
        printErrors: false
        onLoaded: {
            const raw = text().trim();
            if (raw === "") return;
            try {
                const v = JSON.parse(raw);
                if (v.components && typeof v.components === "object") root.components = v.components;
                if (v.binds && typeof v.binds === "object") {
                    const b = JSON.parse(JSON.stringify(root.defaultBinds));
                    for (const id in v.binds) {
                        const x = v.binds[id];
                        if (x && Array.isArray(x.mods) && typeof x.key === "string") b[id] = { mods: x.mods, key: x.key };
                    }
                    root.binds = b;
                }
            } catch (e) {
                console.warn("ShellSettings: cannot parse " + path + ": " + e);
            }
        }
        onLoadFailed: error => {
            if (error !== FileViewError.FileNotFound)
                console.warn("ShellSettings: cannot read " + path + " (error " + error + ")");
        }
    }

    FileView {
        id: hyprConfig
        property string loadedText: ""
        path: root.hyprConfigPath
        watchChanges: true
        printErrors: false
        onLoaded: loadedText = text()
        onLoadFailed: loadedText = ""
        onFileChanged: reload()
    }

    FileView {
        id: bindsFile
        path: root.bindsPath
        printErrors: false
    }

    Process {
        id: settingsDirProc
        command: ["mkdir", "-p", root.stateDir]
        onExited: settingsFile.setText(JSON.stringify({ components: root.components, binds: root.binds }, null, 2) + "\n")
    }

    // Writes the binds file once the hypr folder exists, then reloads Hyprland if it loads the file.
    Process {
        id: hyprDirProc
        command: ["mkdir", "-p", root.hyprDir]
        onExited: {
            bindsFile.setText(root.bindsLua());
            if (root.bindsInstalled) reloadProc.running = true;
        }
    }

    Process {
        id: reloadProc
        command: ["hyprctl", "reload"]
        onExited: root.refreshHyprBinds()
    }

    Process {
        id: bindsProc
        command: ["hyprctl", "binds", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.hyprBinds = JSON.parse(text).map(b => ({ modmask: b.modmask, key: b.key, submap: b.submap || "" }));
                } catch (e) {
                    root.hyprBinds = [];
                }
            }
        }
    }
}
