//@ pragma UseQApplication
import Quickshell
import "modules/dock"
import "modules/bar"
import "modules/wallpaper"
import "modules/applauncher"
import "modules/notifications"
import "modules/workspace"
import "modules/SearchFiles"
import "modules/virtualkeyboard"
import "modules/settings"

ShellRoot {
    readonly property var _wallpaperInit: Wallpaper.currentPath
    readonly property var _wsPickerInit: WorkspacePicker.pickerVisible

    LazyLoader { active: ShellSettings.isEnabled("dock"); AppDock {} }
    LazyLoader { active: ShellSettings.isEnabled("bar"); Bar {} }
    LazyLoader { active: ShellSettings.isEnabled("applauncher"); AppLauncher {} }
    LazyLoader { active: ShellSettings.isEnabled("notifications"); Notifications {} }
    LazyLoader { active: ShellSettings.isEnabled("fileSearch"); SearchFiles {} }
    LazyLoader { active: ShellSettings.isEnabled("wallpaperSelector"); WallpaperSelector {} }
    LazyLoader { active: ShellSettings.isEnabled("virtualKeyboard"); VirtualKeyboard {} }
    Settings {}
}
