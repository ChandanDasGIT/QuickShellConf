# QuickShellConf

My [Quickshell](https://quickshell.org) setup for Hyprland, used on Fedora and Arch.

## Features

| Module | What it does |
|---|---|
| **Bar** | Workspaces, cava visualiser, clock and calendar (opens Merkuro), network speed, workspace picker and wallpaper buttons, battery, power menu. One popup open at a time |
| **Control panel** | Opens from the network / Bluetooth / volume button in the bar (scroll for volume, right-click to mute). Wi-Fi and Bluetooth tiles (click for on / off, details and hotspot settings), volume (click its icon for devices and per-app volumes), brightness, virtual keyboard, Notes, system stats, tray apps, and PureXP on / off for the ViewSonic XG2431 |
| **App launcher** | Fuzzy app search with recently used apps |
| **Notifications** | Notification daemon (replaces swaync) |
| **File search** | Spotlight-style search over home and mounted drives, filterable by folders, music, video and documents |
| **Wallpaper selector** | Card carousel of wallpapers, grouped into themes by folder; the chosen theme (or All) is remembered |
| **Workspace picker** | Grid of workspaces with window shelf; swap workspaces' contents |
| **Virtual keyboard** | On-screen keyboard that types through ydotool |
| **Dock** | macOS-style app dock: pinned and running apps, magnification, right-click for a menu (open or new window, pin or unpin, close all by force-killing the app), drag a file or folder onto it to pin it, window thumbnails on hover (click to focus, ✕ to close). Tray apps sit after All Apps (click to open, right-click for their menu). All Apps button opens an A–Z grid or list of every app, with search and pinning. Hidden until the mouse rests on the bottom screen edge. Pins and the All Apps view are saved in `~/.local/state/quickshell/` |
| **Shell Settings** | App to turn components on or off and record their shortcuts |

## Install Quickshell

**Arch**

```sh
yay -S quickshell-git
```

**Fedora**

```sh
sudo dnf copr enable -y nett00n/hyprland
sudo dnf install -y quickshell
```

### Fedora: build for your Qt version and lock it

Quickshell only runs with the Qt version it was built for. If the packaged build is for a different Qt (as on Fedora 45 with Qt 6.12), rebuild it and lock it so dnf doesn't replace it:

```sh
# Build packages
sudo dnf copr enable -y nett00n/hyprland
sudo dnf install \
    rpm-build cpptrace-devel glslang-devel cli11-devel libdrm-devel \
    mesa-libgbm-devel pam-devel jemalloc-devel qt6-qtbase-private-devel

# Download the source package, check its signature and build it
mkdir -p ~/rpmbuild/SRPMS && cd ~/rpmbuild/SRPMS
dnf download --source quickshell-0.3.2-3.fc45
rpm -K quickshell-0.3.2-3.fc45.src.rpm
rpmbuild --rebuild quickshell-0.3.2-3.fc45.src.rpm

# Install and lock
cd ~/rpmbuild/RPMS/x86_64
sudo dnf install ./quickshell-0.3.2-3.fc45.x86_64.rpm
sudo dnf versionlock add quickshell
```

- Show the lock: `dnf versionlock list`
- Remove it: `sudo dnf versionlock delete quickshell`
- The lock doesn't cover Qt. A move to a new Qt version (e.g. 6.13) needs a new build. Don't use `--allowerasing`, it could remove Quickshell.

## Required packages

**Arch**

```sh
sudo pacman -S --needed \
    quickshell qt6-5compat qt6-declarative qt6-wayland qt6-imageformats \
    ttf-jetbrains-mono-nerd papirus-icon-theme \
    pipewire wireplumber ydotool upower \
    cava playerctl pavucontrol jq fd xdg-utils merkuro ddcutil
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
    cava playerctl pavucontrol jq fd-find xdg-utils merkuro ddcutil
```

## Setup

- **Shell Settings:** run `./install.sh` once. It adds "Shell Settings" to your launcher and connects its shortcuts to Hyprland (it asks before changing `hyprland.lua`). `./install.sh --remove` undoes it.
- **Wallpapers:** put them in `~/Pictures/Wallpapers/`. Each sub-folder is a theme.
- **File search:** folders to skip go in `modules/SearchFiles/exclusions`, file extensions to show go in `modules/SearchFiles/filter`. Folders are always shown.
- **Virtual keyboard:** needs the ydotool daemon running. See [YDoTool.txt](YDoTool.txt).
- **Brightness:** laptop screens need nothing extra. External monitors need `ddcutil` and DDC/CI turned on in the monitor's menu; the slider is hidden if `ddcutil detect` doesn't find the monitor.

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
    ├── bar/                  # Bar, its sections and popups (ControlCenter, Network, Bluetooth, Brightness, ...)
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
