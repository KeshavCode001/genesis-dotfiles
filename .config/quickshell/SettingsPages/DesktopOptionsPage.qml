import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"

ScrollView {
    id: page
    signal closeRequested()
    property string section: "Wallpaper"
    property string transition: "outer"
    readonly property string home: Quickshell.env("HOME")
    readonly property var options: ({
        "Wallpaper": [
            ["Browse wallpapers", ["bash", home + "/.config/hypr/scripts/wallpaper-picker.sh"]],
            ["Open wallpaper folder", ["xdg-open", home + (Theme.themeType === "terminal"
                ? "/.config/hypr/wallpapers-terminal" : "/Pictures/Wallpapers")]]
        ],
        "Lock Screen": [
            ["Lock with Nebula", ["qs", "-n", "-p", home + "/.config/quickshell/nebulalock"]],
            ["Open lock screen configuration", ["xdg-open", home + "/.config/quickshell/nebulalock"]]
        ],
        "Control Center": [["Open sidebar", ["qs", "ipc", "call", "sidepanel", "open"]]],
        "Notifications": [["Open notification center", ["qs", "ipc", "call", "notifications", "open"]]],
        "OSD": [["Configure volume and media indicators", ["qs", "ipc", "call", "mediaosd", "settings"]]],
        "Screenshot": [
            ["Configure screenshot overlay", ["qs", "ipc", "call", "screenshot", "settings"]],
            ["Capture an area", ["bash", home + "/.config/hypr/scripts/screenshot-area.sh"]]
        ],
        "Shell": [["Open TermOS desktop", ["bash", home + "/.config/hypr/scripts/terminal-desktop.sh"]]],
        "Privacy & Security": [["Open lock screen settings", ["qs", "ipc", "call", "settings", "section", "Lock Screen"]]],
        "Services": [["List user services", ["kitty", "--hold", "systemctl", "--user", "list-units", "--type=service"]]],
        "Location": [["Show system time zone", ["kitty", "--hold", "timedatectl", "status"]]],
        "Calendar": [["Open calendar", ["qs", "ipc", "call", "barpopups", "calendar"]]],
        "Power": [["Configure power menu", ["qs", "ipc", "call", "powermenu", "settings"]]],
        "Hooks": [["Open Matugen target configuration", ["xdg-open", home + "/.config/43pr/targets.toml"]]],
        "Advanced": [
            ["Shell and component settings", ["xdg-open", home + "/.config/quickshell/state"]],
            ["Hyprland rules and shortcuts", ["xdg-open", home + "/.config/hypr"]],
            ["Waybar layout and styles", ["xdg-open", home + "/.config/waybar"]],
            ["Rofi applications override", ["python3", home + "/.config/rofi/settings.py", "--edit-advanced"]],
            ["Matugen templates and presets", ["xdg-open", home + "/.config/43pr"]],
            ["VS Code user settings", ["xdg-open", home + "/.config/Code/User"]],
            ["Browser theme and extensions", ["vivaldi", "vivaldi://extensions"]]
        ]
    })
    FileView {
        path: page.home + "/.config/quickshell/hyprquickpaper/settings.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { page.transition = JSON.parse(text()).transition ?? "outer" } catch (_) {} }
    }
    contentWidth: availableWidth
    clip: true

    Column {
        width: page.availableWidth - 8
        spacing: 10
        BarPage.SectionTitle { text: page.section }
        BarPage.Card {
            BarPage.BarChoice {
                visible: page.section === "Wallpaper"
                label: "WALLPAPER TRANSITION"
                options: ["none", "fade", "grow", "outer", "wipe", "wave"]
                current: page.transition
                onPicked: value => Quickshell.execDetached(["bash",
                    page.home + "/.config/hypr/scripts/wallpaper-picker.sh", "--transition", value])
            }
            Repeater {
                model: page.options[page.section] ?? []
                delegate: BarPage.SmallButton {
                    required property var modelData
                    width: parent.width
                    label: modelData[0]
                    onClicked: {
                        if (page.section !== "Privacy & Security") page.closeRequested()
                        Quickshell.execDetached(modelData[1])
                    }
                }
            }
        }
    }
}
