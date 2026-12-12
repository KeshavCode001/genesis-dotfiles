import QtQuick
import Quickshell
import Quickshell.Io

Scope {
    id: root
    function call(service, action) {
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/quickshell/upstream/launch.sh", service, action]);
    }
    IpcHandler {
        target: "barpopups"
        function calendar(): void { root.call("menu", "calendar") }
        function wifi(): void { root.call("menu", "wifi") }
        function bluetooth(): void { root.call("menu", "bluetooth") }
        function media(): void { root.call("menu", "media") }
        function timer(): void { root.call("menu", "timer") }
        function tasks(): void { root.call("menu", "tasks") }
        function power(): void { root.call("menu", "power") }
        function volume(): void { root.call("menu", "volume") }
        function wallpapers(): void { root.call("menu", "wallpapers") }
        function close(): void { root.call("menu", "close") }
        function reloadSettings(): void {}
    }
    IpcHandler {
        target: "sidepanel"
        function keyboard(): void { root.call("edge", "toggle") }
        function toggle(): void { root.call("edge", "toggle") }
        function open(): void { root.call("edge", "open") }
        function close(): void { root.call("edge", "close") }
    }
    IpcHandler {
        target: "notifications"
        function toggle(): void { root.call("menu", "notifications") }
        function open(): void { root.call("menu", "notifications") }
        function close(): void { root.call("menu", "close") }
    }
    IpcHandler {
        target: "qa"
        function toggle(): void { root.call("edge", "toggle") }
        function show(): void { root.call("edge", "open") }
        function hide(): void { root.call("edge", "close") }
    }
}
