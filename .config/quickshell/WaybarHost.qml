import QtQuick
import Quickshell
import Quickshell.Io
import "pocketisland" as Pocket

Scope {
    id: root
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"
    property bool islandMode: false
    property string desktopBar: "waybar"
    property string terminalDesktopBar: "waybar"
    readonly property string activeBar: terminalBar ? terminalDesktopBar : desktopBar
    readonly property bool usingIsland: islandMode && !terminalBar
    readonly property bool terminalBar: Theme.themeType === "terminal"
    property bool desktopBarLoaded: false
    property bool hidden: false
    property bool loaded: false
    readonly property bool pocketVisible: pocketLoader.item !== null
    property var notificationSource

    function notifyPocket(notification) {
        if (pocketVisible) Pocket.ShellState.acceptNotification(notification);
    }

    FileView {
        id: modeFile
        path: root.configHome + "/quickshell/state/panel-mode"
        printErrors: false
        onLoaded: {
            root.islandMode = text().trim() === "island";
            root.loaded = true;
        }
        onLoadFailed: root.loaded = true
    }

    FileView {
        id: desktopBarFile
        path: root.configHome + "/quickshell/state/desktop-bar"
        printErrors: false
        onLoaded: {
            root.desktopBar = text().trim() === "43pr" ? "43pr" : "waybar";
            root.desktopBarLoaded = true;
        }
        onLoadFailed: root.desktopBarLoaded = true
    }

    FileView {
        id: terminalBarFile
        path: root.configHome + "/quickshell/state/terminal-desktop-bar"
        printErrors: false
        onLoaded: root.terminalDesktopBar = text().trim() === "43pr" ? "43pr" : "waybar"
    }

    LazyLoader {
        id: nativeBar
        active: root.loaded && root.desktopBarLoaded && root.activeBar === "43pr"
                && !root.usingIsland && !root.hidden && !Theme.terminalDesktopActive && !barProcess.running
        Scope {
            Bar { edge: "top" }
            Bar { edge: "right" }
            Bar { edge: "bottom" }
            Bar { edge: "left" }
        }
    }

    FileView {
        id: reservation
        property var geometry: ({ edge: "top", size: 0 })
        path: (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache")
              + "/43pr/waybar/reservation.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try { geometry = JSON.parse(text()) } catch (error) { console.warn(error) }
        }
    }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            required property var modelData
            screen: modelData
            readonly property string edge: reservation.geometry.edge
            visible: barProcess.running && reservation.geometry.size > 0
            color: "transparent"
            mask: Region {}
            implicitHeight: 1
            implicitWidth: 1
            anchors {
                top: edge !== "bottom"
                bottom: edge !== "top"
                left: edge !== "right"
                right: edge !== "left"
            }
            exclusionMode: ExclusionMode.Normal
            exclusiveZone: reservation.geometry.size
        }
    }

    Process {
        id: barProcess
        running: root.loaded && root.desktopBarLoaded && root.activeBar === "waybar" && !root.usingIsland
                 && !root.hidden && !Theme.terminalDesktopActive
        command: ["python3", root.configHome + "/waybar/configure.py", "run"]
        stderr: SplitParser { onRead: line => console.warn(line) }
    }

    LazyLoader {
        id: pocketLoader
        active: root.loaded && root.usingIsland && !root.hidden && !Theme.terminalDesktopActive && !barProcess.running
        Pocket.PocketIsland { notificationSource: root.notificationSource }
    }

    IpcHandler {
        target: "bar"
        function toggle(): void {
            root.hidden = !root.hidden;
        }
        function swap(): void {
            if (!root.loaded) return;
            if (root.terminalBar) {
                selectDesktopBar(root.terminalDesktopBar === "43pr" ? "waybar" : "43pr");
                return;
            }
            root.islandMode = !root.islandMode;
            root.hidden = false;
            modeFile.setText(root.islandMode ? "island\n" : root.desktopBar + "\n");
        }
        function mode(): string {
            return root.usingIsland ? "island" : root.activeBar;
        }
        function selectDesktopBar(choice: string): void {
            if (!root.loaded || !root.desktopBarLoaded || !["waybar", "43pr"].includes(choice)) return;
            root.hidden = false;
            if (root.terminalBar) {
                root.terminalDesktopBar = choice;
                terminalBarFile.setText(choice + "\n");
                return;
            }
            root.desktopBar = choice;
            root.islandMode = false;
            desktopBarFile.setText(choice + "\n");
            modeFile.setText(choice + "\n");
        }
        function reload(): void {
            if (barProcess.running) barProcess.signal(12);
        }
        function customize(): void {
            Quickshell.execDetached(["qs", "ipc", "call", "settings", "bar"]);
        }
    }
}
