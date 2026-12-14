pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

QtObject {
    id: root
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"
    property string mode: "minimal"
    property var presets: ({})
    readonly property var preset: presets[mode] ?? presets.minimal ?? ({})
    readonly property string family: preset.fontFamily ?? "Roboto Serif"
    readonly property int weight: preset.fontWeight ?? 700
    readonly property string styleName: weight >= 700 ? "Bold" : ""

    property FileView hubFile: FileView {
        path: root.configHome + "/quickshell/state/hub.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.mode = JSON.parse(text()).themeType ?? "minimal"; } catch (_) {}
        }
    }

    property FileView presetFile: FileView {
        path: root.configHome + "/quickshell/theme-types.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try { root.presets = JSON.parse(text()); } catch (_) {}
        }
    }
}
