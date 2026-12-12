import QtQuick
import Quickshell
import Quickshell.Io
import "pocketisland" as Pocket

Scope {
    id: root
    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config"
    property bool islandMode: false
    property string desktopBar: "waybar"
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

    LazyLoader {
        id: nativeBar
        active: root.loaded && root.desktopBarLoaded && root.desktopBar === "43pr"
                && !root.terminalBar && !root.islandMode && !root.hidden && !Theme.terminalDesktopActive && !barProcess.running
        Scope {
            Bar { edge: "top" }
            Bar { edge: "right" }
            Bar { edge: "bottom" }
            Bar { edge: "left" }
        }
    }

    Process {
        id: barProcess
        running: root.loaded && root.desktopBarLoaded && (root.terminalBar || (root.desktopBar === "waybar" && !root.islandMode))
                 && !root.hidden && !Theme.terminalDesktopActive
        command: ["python3", root.configHome + "/waybar/configure.py", "run"]
        stderr: SplitParser { onRead: line => console.warn(line) }
    }

    LazyLoader {
        id: pocketLoader
        active: root.loaded && root.islandMode && !root.terminalBar && !root.hidden && !Theme.terminalDesktopActive && !barProcess.running
        Pocket.PocketIsland { notificationSource: root.notificationSource }
    }

    IpcHandler {
        target: "bar"
        function toggle(): void {
            root.hidden = !root.hidden;
        }
        function swap(): void {
            if (!root.loaded) return;
            root.islandMode = !root.islandMode;
            root.hidden = false;
            modeFile.setText(root.islandMode ? "island\n" : root.desktopBar + "\n");
        }
        function mode(): string {
            return root.islandMode ? "island" : root.desktopBar;
        }
        function selectDesktopBar(choice: string): void {
            if (!root.loaded || !root.desktopBarLoaded || !["waybar", "43pr"].includes(choice)) return;
            root.desktopBar = choice;
            root.islandMode = false;
            root.hidden = false;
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
