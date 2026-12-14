import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import "../"
import "." as Local

ScrollView {
    id: page
    signal closeRequested()
    property string section: "Wallpaper"
    property string selectedGroup: ""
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
            ["Lock with Hyprlock", ["hyprlock"]]
        ],
        "Control Center": [["Customize sidebar", ["qs", "ipc", "call", "sidepanel", "settings"]]],
        "Notifications": [["Open notification center", ["qs", "ipc", "call", "notifications", "open"]],
                          ["Toggle Do Not Disturb", ["qs", "ipc", "call", "notifications", "dnd"]]],
        "OSD": [["Configure volume and media indicators", ["qs", "ipc", "call", "mediaosd", "settings"]]],
        "Screenshot": [
            ["Configure screenshot overlay", ["qs", "ipc", "call", "screenshot", "settings"]],
            ["Capture an area", ["bash", home + "/.config/hypr/scripts/screenshot-area.sh"]]
        ],
        "Shell": [["Open TermOS desktop", ["bash", home + "/.config/hypr/scripts/terminal-desktop.sh", "--open"]]],
        "Privacy & Security": [["Open lock screen settings", ["qs", "ipc", "call", "settings", "section", "Lock Screen"]]],
        "Services": [["List user services", ["kitty", "--hold", "systemctl", "--user", "list-units", "--type=service"]],
                     ["Open Settings Health", ["qs", "ipc", "call", "settings", "section", "Settings Health"]]],
        "Location": [["Show system time zone", ["kitty", "--hold", "timedatectl", "status"]]],
        "Calendar": [["Open calendar", ["qs", "ipc", "call", "barpopups", "calendar"]]],
        "Power": [["Configure power menu", ["qs", "ipc", "call", "powermenu", "settings"]]],
        "Hooks": [["Reapply desktop theme", ["python3", home + "/.config/43pr/bin/theme.py", "apply"]]],
        "Advanced": [
            ["Browser theme and extensions", ["vivaldi", "vivaldi://extensions"]]
        ]
    })
    readonly property var files: ({
        "Wallpaper": { "Wallpaper preferences": "quickshell/hyprquickpaper/settings.json" },
        "Control Center": { "Sidebar layout and controls": "quickshell/state/sidepanel-state.json" },
        "Notifications": { "Notification behavior": "quickshell/state/sidepanel-state.json" },
        "OSD": { "Media and volume overlays": "quickshell/state/mediaosd-state.json",
                 "Bar indicators": "quickshell/state/bar-state.json" },
        "Screenshot": { "Screenshot overlay": "quickshell/state/screenshotosd-state.json" },
        "Shell": { "Shell behavior": "quickshell/state/hub.json",
                   "Performance and appearance": "quickshell/state/performance.json" },
        "Location": { "Weather city and units": "quickshell/state/bar-state.json" },
        "Calendar": { "Calendar and sidebar behavior": "quickshell/state/sidepanel-state.json" },
        "Power": { "Power menu appearance and actions": "quickshell/state/powermenu-state.json" },
        "Advanced": { "Shell": "quickshell/state/hub.json",
                      "Appearance and performance": "quickshell/state/performance.json",
                      "Display": "quickshell/state/display.json",
                      "Input devices": "quickshell/state/devices.json",
                      "Dock": "quickshell/state/dock.json",
                      "Waybar": "quickshell/state/waybar.json",
                      "Native bar": "quickshell/state/bar-state.json",
                      "Sidebar": "quickshell/state/sidepanel-state.json" }
    })
    readonly property var sectionFiles: files[section] ?? ({})
    readonly property string config: home + "/.config/"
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
                label: "Wallpaper transition"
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
        BarPage.Card {
            visible: filePicker.options.length > 0
            BarPage.BarChoice {
                id: filePicker
                label: "SETTINGS GROUP"
                options: Object.keys(page.sectionFiles)
                current: options.includes(page.selectedGroup) ? page.selectedGroup : (options[0] ?? "")
                onPicked: name => page.selectedGroup = name
            }
            Loader {
                id: configEditor
                width: parent.width
                active: filePicker.current !== ""
                sourceComponent: Local.SettingsFileEditor {
                    path: page.config + (page.sectionFiles[filePicker.current] ?? "")
                }
                Connections {
                    target: filePicker
                    function onCurrentChanged() {
                        if (configEditor.active) {
                            configEditor.active = false;
                            configEditor.active = Qt.binding(() => filePicker.current !== "");
                        }
                    }
                }
            }
        }
    }
}
