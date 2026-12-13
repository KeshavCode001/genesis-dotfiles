import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Hyprland
import "../"

ScrollView {
    id: page
    signal closeRequested()
    property string pendingDispatch: ""
    readonly property var workspaceIds: {
        const ids = new Set([1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
        for (const workspace of Hyprland.workspaces.values)
            if (workspace.id > 0) ids.add(workspace.id);
        return [...ids].sort((a, b) => a - b);
    }

    function selector(toplevel) {
        const address = String(toplevel?.address ?? "").replace(/^0x/, "");
        return /^[a-fA-F0-9]+$/.test(address) ? '"address:0x' + address + '"' : "";
    }

    function focusTarget(dispatch) {
        pendingDispatch = dispatch;
        closeRequested();
        focusAfterClose.restart();
    }

    function matches(win) {
        const query = search.text.trim().toLowerCase();
        return win.workspace?.id > 0 && (!query
            || ((win.title ?? "") + " " + (win.lastIpcObject?.class ?? "")).toLowerCase().includes(query));
    }

    Component.onCompleted: Hyprland.refreshToplevels()

    function workspaceName(id) {
        const ws = Hyprland.workspaces.values.find(workspace => workspace.id === id);
        return ws?.name && ws.name !== String(id) ? ws.name : "Workspace " + id;
    }

    Timer {
        id: focusAfterClose
        interval: 180
        onTriggered: Hyprland.dispatch(page.pendingDispatch)
    }

    clip: true
    contentWidth: availableWidth
    Column {
        width: page.availableWidth - 8
        spacing: 10
        BarPage.SectionTitle { text: "Workspace overview" }
        BarPage.SettingField {
            id: search
            width: parent.width
            placeholderText: "Find a window by title or application"
            Accessible.name: placeholderText
            selectByMouse: true
            onAccepted: {
                const match = Hyprland.toplevels.values.find(win => page.matches(win) && page.selector(win));
                if (match) page.focusTarget("hl.dsp.focus({window = " + page.selector(match) + "})");
            }
        }
        Repeater {
            model: page.workspaceIds
            delegate: BarPage.Card {
                id: card
                required property int modelData
                readonly property var windows: Hyprland.toplevels.values.filter(win =>
                    win.workspace?.id === modelData && page.matches(win))
                visible: !search.text.trim() || windows.length > 0

                BarPage.SmallButton {
                    width: parent.width
                    current: Hyprland.focusedWorkspace?.id === card.modelData
                    label: page.workspaceName(card.modelData) + "  ·  " + card.windows.length
                    onClicked: page.focusTarget("hl.dsp.focus({workspace = " + card.modelData + "})")
                }
                Repeater {
                    model: card.windows
                    delegate: RowLayout {
                        id: row
                        required property var modelData
                        readonly property string address: page.selector(modelData)
                        width: parent.width
                        BarPage.SmallButton {
                            Layout.fillWidth: true
                            label: row.modelData.title || row.modelData.lastIpcObject?.class || "Untitled window"
                            buttonEnabled: !!row.address
                            onClicked: page.focusTarget("hl.dsp.focus({window = " + row.address + "})")
                        }
                        BarPage.SettingCombo {
                            Layout.preferredWidth: 90
                            model: page.workspaceIds
                            currentIndex: page.workspaceIds.indexOf(card.modelData)
                            Accessible.name: "Move " + (row.modelData.title || "window") + " to workspace"
                            enabled: !!row.address
                            onActivated: index => {
                                if (page.workspaceIds[index] !== card.modelData)
                                    Hyprland.dispatch("hl.dsp.window.move({workspace = " + page.workspaceIds[index]
                                                      + ", follow = false, window = " + row.address + "})");
                            }
                        }
                        BarPage.SmallButton {
                            Layout.preferredWidth: 68
                            label: "Close"
                            buttonEnabled: !!row.address
                            onClicked: Hyprland.dispatch("hl.dsp.window.close({window = " + row.address + "})")
                        }
                    }
                }
            }
        }
    }
}
