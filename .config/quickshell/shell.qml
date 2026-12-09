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
    SettingsWindow { widgetState: desktopWidgets }
    RecorderOSD {}
    PowerMenu {}
    WaybarHost {}
    CursorTrail {}
    Todo { id: todo }
    ColorPicker {}
}
