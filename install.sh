#!/usr/bin/env bash
# Sets up the Shell Settings app:
#   - adds its launcher entry (desktop file),
#   - creates ~/.config/hypr/quickshell-binds.lua with the default shortcuts if missing,
#   - comments out the old Quickshell binds in hyprland.lua and loads quickshell-binds.lua instead.
# Asks before every change to hyprland.lua.
#
#   ./install.sh           install
#   ./install.sh --remove  undo all of it
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
hypr_dir="${XDG_CONFIG_HOME:-$HOME/.config}/hypr"
hypr_conf="$hypr_dir/hyprland.lua"
binds="$hypr_dir/quickshell-binds.lua"
apps_dir="${XDG_DATA_HOME:-$HOME/.local/share}/applications"
desktop="$apps_dir/quickshell-settings.desktop"

marker="-- [shell-settings] "
require_comment="-- Added by Shell Settings (Quickshell): shortcuts"
require_line='require("quickshell-binds")'
old_bind_pattern='^[[:space:]]*hl\.bind\(.*(qs|quickshell) ipc call'

ask() {
    local answer
    read -r -p "$1 [y/N] " answer || true
    [[ "$answer" == [yY] || "$answer" == [yY][eE][sS] ]]
}

reload_hyprland() {
    if command -v hyprctl >/dev/null && [[ -n "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
        hyprctl reload >/dev/null && echo "Hyprland reloaded."
    fi
}

install() {
    mkdir -p "$apps_dir"
    sed "s|@ICON@|$repo/install/quickshell-settings.svg|" "$repo/install/quickshell-settings.desktop" > "$desktop"
    echo "Installed launcher entry: $desktop"

    if [[ ! -f "$hypr_conf" ]]; then
        echo "No $hypr_conf found, so shortcuts were not connected. (Only the Lua config is supported.)"
        return
    fi

    mkdir -p "$hypr_dir"
    if [[ ! -f "$binds" ]]; then
        cp "$repo/install/quickshell-binds.default.lua" "$binds"
        echo "Created $binds with the default shortcuts."
    fi

    if grep -qxF "$require_line" "$hypr_conf"; then
        echo "hyprland.lua already loads quickshell-binds.lua."
    else
        if grep -qE "$old_bind_pattern" "$hypr_conf"; then
            echo
            echo "These Quickshell binds in hyprland.lua would clash with the ones Shell Settings manages:"
            grep -nE "$old_bind_pattern" "$hypr_conf"
            if ask "Comment them out?"; then
                sed -i -E "/$old_bind_pattern/s/^/$marker/" "$hypr_conf"
                echo "Commented out."
            else
                echo "Left as they are. Both sets of binds will fire, which toggles things twice."
            fi
        fi
        echo
        echo "To use the shortcuts from Shell Settings, hyprland.lua needs these lines at the end:"
        echo "  $require_comment"
        echo "  $require_line"
        if ask "Add them?"; then
            [[ -n "$(tail -c1 "$hypr_conf")" ]] && echo >> "$hypr_conf"
            printf '%s\n%s\n' "$require_comment" "$require_line" >> "$hypr_conf"
            echo "Added."
        else
            echo "Not added. Shortcuts from Shell Settings won't work until it is."
        fi
    fi

    reload_hyprland
    echo
    echo "Done. Open it with: qs ipc call settings toggle (or 'Shell Settings' in the launcher)."
}

remove() {
    if [[ -f "$desktop" ]]; then
        rm "$desktop"
        echo "Removed $desktop"
    fi

    if [[ -f "$hypr_conf" ]] && { grep -qxF "$require_line" "$hypr_conf" || grep -qF "$marker" "$hypr_conf"; }; then
        echo "hyprland.lua: remove the quickshell-binds.lua line and restore the old Quickshell binds."
        if ask "Go ahead?"; then
            local tmp
            tmp="$(mktemp)"
            awk -v c="$require_comment" -v r="$require_line" -v m="$marker" '
                $0 == c || $0 == r { next }
                index($0, m) == 1 { $0 = substr($0, length(m) + 1) }
                { print }
            ' "$hypr_conf" > "$tmp"
            cat "$tmp" > "$hypr_conf"
            rm "$tmp"
            echo "hyprland.lua restored."
        fi
    fi

    # Only delete the binds file once hyprland.lua no longer loads it, or Hyprland would fail to load its config.
    if [[ -f "$binds" ]]; then
        if [[ -f "$hypr_conf" ]] && grep -qxF "$require_line" "$hypr_conf"; then
            echo "Kept $binds because hyprland.lua still loads it."
        else
            rm "$binds"
            echo "Removed $binds"
        fi
    fi

    reload_hyprland
}

case "${1:-}" in
    "") install ;;
    --remove) remove ;;
    *) echo "Usage: $0 [--remove]" >&2; exit 2 ;;
esac
