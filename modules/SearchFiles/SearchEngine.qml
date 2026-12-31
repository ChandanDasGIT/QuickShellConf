import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: engine

    property string query: ""
    property var rawResults: []
    property bool isSearching: false
    // Share of the drives that have been searched, 0 to 1.
    property real progress: 0
    property int driveCount: 0
    property int debounceMs: 150
    property int currentGeneration: 0

    property string selectedCategory: "all"   // all, folder, music, video, document
    property string folderFilter: "all"       // all, hidden, normal
    property string extFilter: "all"

    readonly property var musicExts: ["mp3","flac","wav","m4a","ogg","opus"]
    readonly property var videoExts: ["mp4","mkv","webm","mov","avi"]
    readonly property var docExts: ["doc","docx","docm","dot","dotx","xls","xlsx","xlsm","xlsb","xlt","xltx","ppt","pptx","pptm","pps","ppsx","pdf","txt"]

    function extOf(path) {
        const base = path.split("/").pop();
        const idx = base.lastIndexOf(".");
        return idx > 0 ? base.slice(idx + 1).toLowerCase() : "";
    }

    function categoryOf(item) {
        if (item.type === "dir") return "folder";
        const ext = extOf(item.path);
        if (musicExts.includes(ext)) return "music";
        if (videoExts.includes(ext)) return "video";
        if (docExts.includes(ext)) return "document";
        return "other";
    }

    // The hits that pass the filters, in the order they were found.
    readonly property ListModel results: ListModel {}
    // Read from the search but not shown yet.
    property var pending: []
    // The list still shows the previous search, until this one finds something.
    property bool stale: false
    signal replaced()

    function accepts(item) {
        if (selectedCategory === "all") return true;
        const cat = categoryOf(item);
        if (cat !== selectedCategory) return false;
        if (selectedCategory === "folder") {
            if (folderFilter === "all") return true;
            const isHidden = item.path.split("/").pop().startsWith(".");
            return folderFilter === "hidden" ? isHidden : !isHidden;
        }
        return extFilter === "all" || extOf(item.path) === extFilter;
    }

    function clearResults() {
        rawResults = [];
        results.clear();
        stale = false;
        replaced();
    }

    function flush() {
        if (pending.length === 0) return;
        const found = pending;
        pending = [];
        if (stale) clearResults();
        for (const item of found) rawResults.push(item);
        results.append(found.filter(accepts));
    }

    function refilter() {
        results.clear();
        results.append(rawResults.filter(accepts));
    }
    onSelectedCategoryChanged: refilter()
    onFolderFilterChanged: refilter()
    onExtFilterChanged: refilter()

    // Lines are "<generation> TAB <kind> TAB <value>"; lines of an older search are ignored.
    function readLine(line) {
        const a = line.indexOf("\t");
        if (a === -1 || line.slice(0, a) !== String(currentGeneration)) return;
        const kind = line[a + 1];
        const value = line.slice(a + 3);
        if (kind === "D" || kind === "F") {
            pending.push({ type: kind === "D" ? "dir" : "file", path: value });
        } else if (kind === "N") {
            driveCount = Number(value);
        } else if (kind === "P") {
            progress = Math.min(1, progress + 1 / Math.max(1, driveCount));
        } else if (kind === "E") {
            flush();
            if (stale) clearResults();
            progress = 1;
            isSearching = false;
        }
    }

    Timer {
        interval: 100
        repeat: true
        running: engine.isSearching
        onTriggered: engine.flush()
    }

    function stop() {
        debounceTimer.stop();
        engine.currentGeneration++;
        engine.isSearching = false;
        engine.pending = [];
        if (searchProc.running) {
            searchProc.running = false;
        }
    }

    function resetFilters() {
        selectedCategory = "all";
        folderFilter = "all";
        extFilter = "all";
    }

    onQueryChanged: {
        const q = query.trim();
        if (q.length < 2) {
            stop();
            clearResults();
            return;
        }
        debounceTimer.restart();
    }

    Timer {
        id: debounceTimer
        interval: engine.debounceMs
        repeat: false
        onTriggered: {
            if (searchProc.running) {
                searchProc.running = false;
            }

            engine.pending = [];
            engine.stale = true;
            engine.progress = 0;
            engine.driveCount = 0;
            engine.isSearching = true;
            engine.currentGeneration++;

            searchProc.command = [
                "bash", "-c",
                'query="$1"; gen="$2"; ' +
                'base_dir="$HOME/.config/quickshell/modules/SearchFiles"; ' +
                'excl_file="$base_dir/exclusions"; ' +
                'filter_file="$base_dir/filter"; ' +

                // Baseline noise excludes, always on, regardless of user's file
                'default_excludes=(".git" ".cache" ".npm" ".cargo" ".rustup" "node_modules" ' +
                '"__pycache__" ".venv" "venv" "target" "build" "dist" ".local/share/Trash" ".steam" ".wine"); ' +

                // 1. Gather roots
                'mapfile -t targets < <(' +
                '  printf "%s\\n" "$HOME"; ' +
                '  findmnt -lno TARGET 2>/dev/null | grep -E "^/(run/media|mnt|media|data|storage)/"' +
                '); ' +
                'valid=(); ' +
                'for t in "${targets[@]}"; do [ -d "$t" ] && valid+=("$t"); done; ' +
                'printf "\\n%s\\tN\\t%d\\n" "$gen" "${#valid[@]}"; ' +

                // 2. Parse exclusions (default + user file), anchored at any depth via **/
                'fd_excludes=(); ' +
                'for e in "${default_excludes[@]}"; do fd_excludes+=(--exclude "**/$e"); done; ' +
                'if [ -f "$excl_file" ]; then ' +
                '  while IFS= read -r line || [ -n "$line" ]; do ' +
                '    line=$(echo "$line" | sed -e "s/#.*//" -e "s/^[[:space:]]*//" -e "s/[[:space:]]*$//"); ' +
                '    [ -n "$line" ] && fd_excludes+=(--exclude "**/$line"); ' +
                '  done < "$excl_file"; ' +
                'fi; ' +

                // 3. Parse filter file (allowed extensions)
                'exts=""; ' +
                'if [ -f "$filter_file" ]; then ' +
                '  while IFS= read -r ext || [ -n "$ext" ]; do ' +
                '    ext=$(echo "$ext" | sed -e "s/#.*//" -e "s/^[[:space:]]*//" -e "s/[[:space:]]*$//" -e "s/^\\.//"); ' +
                '    [ -n "$ext" ] && exts="$exts ${ext,,}"; ' +
                '  done < "$filter_file"; ' +
                'fi; ' +

                // 4. Scans one root. Prints directories with a trailing slash.
                'read -ra words <<< "$query"; ' +
                'and_args=(); for w in "${words[@]:1}"; do and_args+=("--and=$w"); done; ' +
                'scan() { ' +
                '  local root="$1" win=(); ' +
                '  if ! command -v fd >/dev/null 2>&1; then ' +
                '    find "$root" \\( -type d -printf "%p/\\n" -o -type f -printf "%p\\n" \\) 2>/dev/null; return; ' +
                '  fi; ' +
                '  [ -d "$root/Windows/System32" ] && win=(--exclude "/Windows" --exclude "/Program Files" --exclude "/Program Files (x86)"); ' +
                '  fd --type d --type f --hidden --one-file-system --fixed-strings -i "${fd_excludes[@]}" "${win[@]}" "${and_args[@]}" -- "${words[0]}" "$root" 2>/dev/null; ' +
                '}; ' +

                // 5. Keep names with all words and an allowed extension. Flushed line by line, so
                //    hits show at once and lines of different roots don't mix.
                'keep() { Q="${words[*]}" EXTS="$exts" GEN="$gen" awk \'' +
                'BEGIN { nw = split(tolower(ENVIRON["Q"]), w, " "); ne = split(ENVIRON["EXTS"], e, " "); for (i = 1; i <= ne; i++) ok[e[i]] = 1 } ' +
                '{ ' +
                '  path = $0; dir = sub(/\\/$/, "", path); ' +
                '  n = path; sub(/^.*\\//, "", n); n = tolower(n); ' +
                '  for (i = 1; i <= nw; i++) if (!index(n, w[i])) next; ' +
                '  ext = ""; if (!dir && match(n, /\\.[^.]*$/) && RSTART > 1) ext = substr(n, RSTART + 1); ' +
                '  if (!dir && ne && !(ext in ok)) next; ' +
                '  printf "%s\\t%s\\t%s\\n", ENVIRON["GEN"], (dir ? "D" : "F"), path; fflush() ' +
                '}\'; }; ' +

                // 6. All roots at once, each in its own process group so that stopping the search
                //    stops its scans too
                'exec 2>/dev/null; set -m; pids=(); ' +
                'trap \'for p in "${pids[@]}"; do kill -- "-$p"; done; exit 143\' TERM; ' +
                'for root in "${valid[@]}"; do ' +
                '  { trap - TERM; scan "$root" | keep; printf "%s\\tP\\t\\n" "$gen"; } & pids+=("$!"); ' +
                'done; ' +
                'wait; printf "%s\\tE\\t\\n" "$gen"',
                "_",
                engine.query.trim(),
                String(engine.currentGeneration)
            ];
            searchProc.running = true;
        }
    }

    Process {
        id: searchProc
        stdout: SplitParser {
            onRead: line => engine.readLine(line)
        }
    }
}
