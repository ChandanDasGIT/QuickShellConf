# QuickShellConf

My [Quickshell](https://quickshell.org) setup for Hyprland, used on Fedora and Arch.

## Features

| Module | What it does |
|---|---|
| **Bar** | Workspaces, cava visualiser, clock and calendar (opens Merkuro), network speed, Wi-Fi with hotspot settings, Bluetooth, CPU / RAM / GPU stats and free space per drive, fan speed, volume (opens pavucontrol), system tray, Notes popup. One popup open at a time |
| **App launcher** | Fuzzy app search with recently used apps |
| **Notifications** | Notification daemon (replaces swaync) |
| **File search** | Spotlight-style search over home and mounted drives, filterable by folders, music, video and documents |
| **Wallpaper selector** | Card carousel of wallpapers, grouped into themes by folder; the chosen theme (or All) is remembered |
| **Workspace picker** | Grid of workspaces with window shelf; swap workspaces' contents |
| **Virtual keyboard** | On-screen keyboard that types through ydotool |
| **Dock** | macOS-style app dock: pinned and running apps, magnification, right-click to pin or unpin, window thumbnails on hover (click to focus, ✕ to close). Tray apps with no open window sit after All Apps (click to open, right-click for their menu). All Apps button opens an A–Z grid or list of every app, with search and pinning. Hidden until the mouse rests on the bottom screen edge. Pins and the All Apps view are saved in `~/.local/state/quickshell/` |
| **Shell Settings** | App to turn components on or off and record their shortcuts |

## Install Quickshell

**Arch**

```sh
yay -S quickshell-git
```

**Fedora**

```sh
sudo dnf copr enable -y solopasha/hyprland
sudo dnf install -y quickshell
```

## Required packages

**Arch**

```sh
sudo pacman -S --needed \
    quickshell qt6-5compat qt6-declarative qt6-wayland qt6-imageformats \
    ttf-jetbrains-mono-nerd papirus-icon-theme \
    pipewire wireplumber ydotool upower \
    cava playerctl pavucontrol jq fd fzf xdg-utils merkuro
```

**Fedora**

```sh
# Nerd Fonts repo
sudo dnf copr enable -y che/nerd-fonts

sudo dnf install -y \
    quickshell \
    qt6-qt5compat qt6-qtdeclarative qt6-qtwayland qt6-qtimageformats \
    nerd-fonts-JetBrainsMono papirus-icon-theme \
    pipewire wireplumber ydotool upower \
    cava playerctl pavucontrol jq fd-find fzf xdg-utils merkuro
```

## Setup

- **Shell Settings:** run `./install.sh` once. It adds "Shell Settings" to your launcher and connects its shortcuts to Hyprland (it asks before changing `hyprland.lua`). `./install.sh --remove` undoes it.
- **Wallpapers:** put them in `~/Pictures/Wallpapers/`. Each sub-folder is a theme.
- **File search:** folders to skip go in `modules/SearchFiles/exclusions`, file extensions to show go in `modules/SearchFiles/filter`. Folders are always shown.
- **Virtual keyboard:** needs the ydotool daemon running. See [YDoTool.txt](YDoTool.txt).

## Keybindings

Set them in Shell Settings → Shortcuts. They are saved to `~/.config/hypr/quickshell-binds.lua`. Defaults:

| Keys | Opens |
|---|---|
| Super + Tab | Dock |
| Super + Space | App launcher |
| Super + N | Notification centre |
| Super + W | Workspace picker |
| Ctrl + Shift + Space | File search |
| Ctrl + Shift + W | Wallpaper selector |
| Super + X | Notes popup |

Every IPC target, called with `qs ipc call <target> toggle`:

| Target | Opens |
|---|---|
| `applauncher` | App launcher |
| `notifications` | Notification centre |
| `fileSearch` | File search |
| `wallpaperSelector` | Wallpaper selector |
| `workspaces` | Workspace picker |
| `notes` | Notes popup |
| `virtualKeyboard` | Virtual keyboard |
| `dock` | Dock (show / hide) |
| `settings` | Shell Settings |

## Layout

```
~/.config/quickshell/
├── shell.qml                 # Entry point, loads the modules switched on in Shell Settings
├── install.sh                # Installs Shell Settings (launcher entry, Hyprland shortcuts)
├── install/                  # Desktop file, icon and default shortcuts used by install.sh
├── YDoTool.txt               # ydotool setup for the virtual keyboard
└── modules/
    ├── applauncher/          # App launcher
    ├── bar/                  # Bar, its sections and popups (Network, Bluetooth, SysUtil, Notes, Tray, ...)
    │   ├── Notes/            # Notes tabs (every .txt file is a tab)
    │   └── cava/             # cava config for the bar visualiser
    ├── dock/                 # Dock and All Apps
    ├── notifications/        # Notification daemon
    ├── SearchFiles/          # File search, its exclusions and filter lists
    ├── settings/             # Shell Settings app
    ├── virtualkeyboard/      # On-screen keyboard
    ├── wallpaper/            # Wallpaper service, selector and reveal shader
    └── workspace/            # Workspace picker, swap and window shelf
```
