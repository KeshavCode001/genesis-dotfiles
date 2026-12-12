import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland

Scope {
    id: root
    property bool showing: false
    property bool media: false
    property var display: null
    property var messages: []
    readonly property string modelName: "qwen3.5:4b"
    readonly property var player: Mpris.players.values.find(p => p.isPlaying)
        ?? Mpris.players.values[0] ?? null

    function append(role, content) {
        messages = [...messages, {role, content}];
    }

    IpcHandler {
        target: "starSidebar"
        function toggle(): void {
            if (!root.showing)
                root.display = Hyprland.focusedMonitor?.screen ?? Quickshell.screens[0];
            root.showing = !root.showing;
        }
    }

    Process {
        id: request
        property string body
        command: ["curl", "-fsS", "--max-time", "180", "-H", "Content-Type: application/json",
                  "--data-binary", body, "http://127.0.0.1:11434/api/chat"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!text.trim()) return;
                try {
                    const answer = JSON.parse(text).message?.content;
                    root.append(answer ? "assistant" : "notice", answer || "Ollama returned an empty response.");
                } catch (_) {
                    root.append("notice", "Could not read the Ollama response.");
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.append("notice", "Could not reach the local Ollama model.");
        }
    }

    LazyLoader {
        active: root.showing
        PanelWindow {
            screen: root.display
            anchors { top: true; bottom: true; left: true }
            margins { left: 8; top: 8; bottom: 8 }
            implicitWidth: Math.min(410, (root.display?.width ?? 426) - 16)
            color: "transparent"
            exclusionMode: ExclusionMode.Normal
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.namespace: "43pr-star-sidebar"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand

            Rectangle {
                anchors.fill: parent
                radius: Theme.panelRadius
                color: Theme.bg
                border.color: Theme.accent

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    spacing: 12

                    RowLayout {
                        Layout.fillWidth: true
                        StarSidebarButton { text: "✦  AI"; checkable: true; checked: !root.media; onClicked: root.media = false }
                        StarSidebarButton { text: "♫  Media"; checkable: true; checked: root.media; onClicked: root.media = true }
                        Item { Layout.fillWidth: true }
                        StarSidebarButton { text: "×"; Accessible.name: "Close sidebar"; onClicked: root.showing = false }
                    }

                    ColumnLayout {
                        visible: !root.media
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        Label { text: root.modelName + " · Local"; color: Theme.textDim; font.family: Theme.fontFamily; font.pixelSize: 13 }
                        ListView {
                            id: chat
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 15
                            model: root.messages
                            onCountChanged: Qt.callLater(() => chat.positionViewAtEnd())
                            delegate: Column {
                                required property var modelData
                                width: chat.width - 8
                                spacing: 5
                                Text {
                                    text: modelData.role === "user" ? "You" : modelData.role === "assistant" ? "AI" : "Ollama"
                                    color: Theme.accentSolid
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 14
                                }
                                TextEdit {
                                    width: parent.width
                                    text: modelData.content
                                    textFormat: TextEdit.PlainText
                                    readOnly: true
                                    selectByMouse: true
                                    wrapMode: TextEdit.Wrap
                                    color: Theme.text
                                    font.family: Theme.fontFamily
                                    font.pixelSize: 15
                                }
                            }
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            TextField {
                                id: prompt
                                Layout.fillWidth: true
                                color: Theme.text
                                placeholderTextColor: Theme.textDim
                                font.pixelSize: 14
                                font.family: Theme.fontFamily
                                background: Rectangle {
                                    color: Qt.alpha(Theme.accentSolid, 0.09)
                                    radius: Theme.panelRadius
                                }
                                placeholderText: request.running ? "Thinking…" : "Ask a question…"
                                enabled: !request.running
                                Keys.onEscapePressed: root.showing = false
                                onAccepted: send.clicked()
                            }
                            StarSidebarButton {
                                id: send
                                text: "↑"
                                Accessible.name: "Send"
                                enabled: !request.running && prompt.text.trim() !== ""
                                onClicked: {
                                    const question = prompt.text.trim();
                                    if (!question || request.running) return;
                                    root.append("user", question);
                                    prompt.clear();
                                    request.body = JSON.stringify({model: root.modelName, stream: false,
                                        messages: root.messages.filter(message => message.role !== "notice")});
                                    request.running = true;
                                }
                            }
                            StarSidebarButton {
                                text: "Clear"
                                enabled: !request.running && root.messages.length > 0
                                onClicked: root.messages = []
                            }
                        }
                    }

                    ColumnLayout {
                        visible: root.media
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 12
                        Image {
                            Layout.alignment: Qt.AlignHCenter
                            Layout.preferredWidth: 220
                            Layout.preferredHeight: 220
                            source: root.player?.trackArtUrl ?? ""
                            visible: status === Image.Ready
                            asynchronous: true
                            fillMode: Image.PreserveAspectFit
                            sourceSize: Qt.size(440, 440)
                        }
                        Label {
                            Layout.fillWidth: true
                            text: root.player?.trackTitle || "Nothing playing"
                            color: Theme.text
                            wrapMode: Text.Wrap
                            font.family: Theme.fontFamily
                            font.pixelSize: 20
                        }
                        Label {
                            Layout.fillWidth: true
                            text: root.player?.trackArtist ?? ""
                            font.family: Theme.fontFamily
                            font.pixelSize: 15
                            color: Theme.textDim
                            wrapMode: Text.Wrap
                        }
                        RowLayout {
                            StarSidebarButton { text: "⏮"; enabled: root.player?.canGoPrevious ?? false; onClicked: root.player.previous() }
                            StarSidebarButton { text: root.player?.isPlaying ? "⏸" : "▶"; enabled: root.player?.canTogglePlaying ?? false; onClicked: root.player.togglePlaying() }
                            StarSidebarButton { text: "⏭"; enabled: root.player?.canGoNext ?? false; onClicked: root.player.next() }
                        }
                        Item { Layout.fillHeight: true }
                    }
                }
            }
        }
    }
}
