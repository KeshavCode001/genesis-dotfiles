//@ pragma UseQApplication
import Quickshell
import "colorpicker"
import "upstream" as Upstream

ShellRoot {
    VolumeOsd {}
    ScreenshotOsd {}
    DesktopWidgets { id: desktopWidgets }
    Upstream.Bridge {}
    KeybindCheatSheet {}
    GenesisDock { id: desktopDock }
    SettingsWindow { widgetState: desktopWidgets; dockState: desktopDock }
    RecorderOSD {}
    PowerMenu {}
    WaybarHost {}
    CursorTrail {}
    Todo { id: todo }
    ColorPicker {}
}
