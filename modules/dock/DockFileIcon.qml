// The file-specific side of a pinned file or folder: its name, type icon, menu entries, and
// opening it. DockAppIcon draws it. A pin whose file is gone is removed when it is used.
import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: file
    required property var dock
    // Empty when the dock icon is an app.
    property string path: ""

    readonly property string name: path.split("/").pop() || path
    property string iconSource: ""

    readonly property var menuEntries: [
        { text: "Open", run: () => use("open") },
        { text: "Show in folder", run: () => use("show") },
        { text: "Unpin from Dock", run: () => dock.togglePin(path) }
    ]

    function open() {
        use("open");
    }

    function use(action) {
        if (path === "" || check.running) return;
        check.action = action;
        check.running = true;
    }

    function openFolder(folder) {
        const browser = DesktopEntries.byId("ChaoticFiles");
        Quickshell.execDetached(browser ? [...browser.command, folder] : ["gio", "open", folder]);
    }

    // Asks for the default app by file type first: "gio open" alone prefers the app set for file:// links.
    function openByType() {
        Quickshell.execDetached(["sh", "-c", `
            type=$(LC_ALL=C gio info -a standard::content-type "$1" 2>/dev/null | sed -n 's/^ *standard::content-type: //p')
            app=$(LC_ALL=C gio mime "$type" 2>/dev/null | sed -n '1s/^Default application for .*: //p')
            [ -n "$app" ] && exec gtk-launch "$app" "$1"
            exec gio open "$1"`, "sh", path]);
    }

    // Opens the containing folder in ChaoticFiles with the item highlighted, starting ChaoticFiles if
    // needed. If another file manager holds the D-Bus name, only the folder is opened.
    function showInFolder() {
        const folder = path.replace(/\/[^\/]*$/, "") || "/";
        const browser = DesktopEntries.byId("ChaoticFiles");
        if (!browser) {
            openFolder(folder);
            return;
        }
        Quickshell.execDetached(["sh", "-c", `
            item=$1; folder=$2; shift 2
            name=org.freedesktop.FileManager1
            owner() {
                pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s $name 2>/dev/null | cut -d ' ' -f 2)
                [ -n "$pid" ] && cat "/proc/$pid/comm"
            }
            now=$(owner)
            if [ -z "$now" ]; then
                "$@" --dbus &
                for i in $(seq 100); do
                    now=$(owner)
                    [ -n "$now" ] && break
                    sleep 0.1
                done
            fi
            [ "$now" = appChaoticFiles ] || exec "$@" "$folder"
            exec busctl --user call $name /org/freedesktop/FileManager1 $name ShowItems ass 1 "$item" "" >/dev/null`,
            "sh", path, folder, ...browser.command]);
    }

    Process {
        id: check
        property string action: ""
        command: ["sh", "-c", 'if [ -d "$1" ]; then echo folder; elif [ -e "$1" ]; then echo file; else echo missing; fi', "sh", file.path]
        stdout: StdioCollector {
            onStreamFinished: {
                const kind = text.trim();
                if (kind === "missing") file.dock.togglePin(file.path);
                else if (kind === "") return;
                else if (check.action === "show") file.showInFolder();
                else if (kind === "folder") file.openFolder(file.path);
                else file.openByType();
            }
        }
    }

    // Asked again when the dock opens until the file is found, for drives mounted later.
    property bool typeKnown: false
    function findIcon() {
        if (path !== "" && !typeKnown) iconLookup.running = true;
    }
    Component.onCompleted: findIcon()
    readonly property bool dockShown: dock.revealed
    onDockShownChanged: if (dockShown) findIcon()

    // Prints whether the file was found, then its icon file. The icon comes from the desktop's
    // icon theme (and the themes it inherits), because the shell's own theme has app icons only.
    Process {
        id: iconLookup
        command: ["sh", "-c", `
            names=$(LC_ALL=C gio info -a standard::icon "$1" 2>/dev/null | sed -n 's/^ *standard::icon: //p' | tr -d ',')
            [ -n "$names" ] && echo known || echo unknown
            theme=$(gsettings get org.gnome.desktop.interface icon-theme 2>/dev/null | tr -d "'")
            dirs="$HOME/.icons:\${XDG_DATA_HOME:-$HOME/.local/share}/icons:$(printf %s "\${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" | sed 's#/*:#/icons:#g; s#/*$#/icons#')"
            IFS=:
            parents=$(for d in $dirs; do sed -n 's/^Inherits=//p' "$d/$theme/index.theme" 2>/dev/null; done | tr ',' ':' | tr '\\n' ':')
            for t in $theme $parents Adwaita; do
                [ -n "$t" ] || continue
                files=$(for d in $dirs; do
                    [ -d "$d/$t" ] && find -L "$d/$t" -path '*symbolic*' -prune -o \\( -path '*/mimetypes/*' -o -path '*/places/*' \\) \\( -name '*.svg' -o -name '*.png' \\) -print 2>/dev/null
                done)
                IFS=' '
                for n in $names text-x-generic; do
                    # Scalable first, then the largest size.
                    hit=$(printf '%s\\n' "$files" | grep -F -e "/$n.svg" -e "/$n.png" \
                        | sed -E 's#^(.*/scalable/.*)$#9999 \\1#; t; s#^(.*/([0-9]+)(x[0-9]+)?(@[0-9]+x?)?/.*)$#\\2 \\1#; t; s#^#0 #' \
                        | sort -rn | head -n 1 | cut -d ' ' -f 2-)
                    [ -n "$hit" ] && { echo "$hit"; exit; }
                done
                IFS=:
            done`, "sh", file.path]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n");
                file.typeKnown = lines[0] === "known";
                if (lines.length > 1) file.iconSource = "file://" + lines[1].split("/").map(encodeURIComponent).join("/");
            }
        }
    }
}
