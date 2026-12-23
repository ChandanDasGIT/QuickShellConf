import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: engine

    property string query: ""
    property var rawResults: []
    property bool isSearching: searchProc.running
    property int debounceMs: 150
    property int maxResults: 35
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

    property var results: {
        const filtered = rawResults.filter(item => {
            if (selectedCategory === "all") return true;
            const cat = categoryOf(item);
            if (selectedCategory === "folder") {
                if (cat !== "folder") return false;
                if (folderFilter === "all") return true;
                const isHidden = item.path.split("/").pop().startsWith(".");
                return folderFilter === "hidden" ? isHidden : !isHidden;
            }
            if (cat !== selectedCategory) return false;
            if (extFilter === "all") return true;
            return extOf(item.path) === extFilter;
        });
        return filtered.slice(0, maxResults);
    }

    function stop() {
        debounceTimer.stop();
        engine.currentGeneration++;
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
            engine.rawResults = [];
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

            engine.rawResults = [];
            engine.currentGeneration++;

            searchProc.command = [
                "bash", "-c",
                'query="$1"; gen="$2"; limit="$3"; ' +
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
                '[ ${#valid[@]} -eq 0 ] && exit 0; ' +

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

                // 4. One scan per root. Prints directories with a trailing slash.
                'read -ra words <<< "$query"; ' +
                'and_args=(); for w in "${words[@]:1}"; do and_args+=("--and=$w"); done; ' +
                'scan() { ' +
                '  local root win; ' +
                '  if ! command -v fd >/dev/null 2>&1; then ' +
                '    find "${valid[@]}" \\( -type d -printf "%p/\\n" -o -type f -printf "%p\\n" \\) 2>/dev/null; return; ' +
                '  fi; ' +
                '  for root in "${valid[@]}"; do ' +
                '    win=(); ' +
                '    [ -d "$root/Windows/System32" ] && win=(--exclude "/Windows" --exclude "/Program Files" --exclude "/Program Files (x86)"); ' +
                '    fd --type d --type f --hidden --one-file-system --fixed-strings -i "${fd_excludes[@]}" "${win[@]}" "${and_args[@]}" -- "${words[0]}" "$root" 2>/dev/null; ' +
                '  done; ' +
                '}; ' +

                // 5. Rank by name: exact, starts with, word starts with, contains, all words present;
                //    ties go to the shorter name, then the shallower path
                'printf "G\\t%s\\n" "$gen"; ' +
                'scan | Q="${words[*]}" EXTS="$exts" awk \'' +
                'BEGIN { q = tolower(ENVIRON["Q"]); nw = split(q, w, " "); ne = split(ENVIRON["EXTS"], e, " "); for (i = 1; i <= ne; i++) ok[e[i]] = 1 } ' +
                '{ ' +
                '  path = $0; dir = sub(/\\/$/, "", path); ' +
                '  n = path; sub(/^.*\\//, "", n); n = tolower(n); ' +
                '  for (i = 1; i <= nw; i++) if (!index(n, w[i])) next; ' +
                '  ext = ""; stem = n; ' +
                '  if (!dir && match(n, /\\.[^.]*$/) && RSTART > 1) { ext = substr(n, RSTART + 1); stem = substr(n, 1, RSTART - 1) } ' +
                '  if (!dir && ne && !(ext in ok)) next; ' +
                '  at = index(n, q); ' +
                '  if (n == q || stem == q) s = 0; else if (at == 1) s = 1; else if (!at) s = 4; ' +
                '  else { s = 3; r = n; off = 0; while ((k = index(r, q)) > 0) { if (off + k > 1 && substr(n, off + k - 1, 1) !~ /[[:alnum:]]/) { s = 2; break } off += k; r = substr(n, off + 1) } } ' +
                '  key = dir ? (substr(n, 1, 1) == "." ? "/hidden" : "/normal") : "." ext; gsub(/\\t/, " ", key); ' +
                '  printf "%d\\t%d\\t%d\\t%s\\t%s\\t%s\\n", s, length(n), gsub(/\\//, "/", path), key, (dir ? "D" : "F"), path ' +
                '}\' | sort -t "$(printf "\\t")" -k1,1n -k2,2n -k3,3n -k6 | ' +

                // 6. Keep enough of each kind to fill every category and extension filter
                'awk -F "\\t" -v limit="$limit" \'c[$4]++ < limit { p = $0; for (i = 0; i < 4; i++) sub(/^[^\\t]*\\t/, "", p); print p }\'',
                "_",
                engine.query.trim(),
                String(engine.currentGeneration),
                String(engine.maxResults)
            ];
            searchProc.running = true;
        }
    }

    Process {
        id: searchProc
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                if (lines[0] !== "G\t" + engine.currentGeneration) return;
                engine.rawResults = lines.slice(1).filter(l => l.length > 2)
                    .map(l => ({ type: l[0] === "D" ? "dir" : "file", path: l.slice(2) }));
            }
        }
    }
}
