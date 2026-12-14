import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell.Io
import qs.Asura

Item {
    id: page
    property real fillOpacity: -1
    readonly property color controlSurface: fillOpacity < 0 ? Colors.cfg.surfaceContainer
        : Qt.alpha(Colors.cfg.surfaceContainer, fillOpacity)
    required property string provider
    required property string helper
    required property string folder
    required property int cornerRadius
    signal selected(string path)
    property var results: []
    property int pageNumber: 1
    property int pages: 1
    property string status: ""
    property string submittedQuery: ""
    property bool initialized: false
    property string minimumResolution: ""

    readonly property bool busy: request.running
    implicitWidth: 1050
    implicitHeight: 470

    function search(number) {
        if (busy) return;
        pageNumber = number;
        status = "Searching " + provider + "…";
        request.command = ["python3", helper, "search", submittedQuery,
            minimumResolution, String(number)];
        request.running = true;
    }

    Component.onCompleted: {
        initialized = true;
        search(1);
    }
    onHelperChanged: {
        if (!initialized) return;
        results = [];
        pages = 1;
        if (busy) request.running = false;
        else search(1);
    }

    Process {
        id: request
        onExited: if (command[1] !== page.helper) page.search(1)
        stderr: StdioCollector { id: requestError }
        stdout: StdioCollector {
            onStreamFinished: {
                if (request.command[1] !== page.helper) return;
                try {
                    const reply = JSON.parse(text);
                    if (reply.error) page.status = reply.error;
                    else if (reply.path) {
                        page.status = "";
                        page.selected(reply.path);
                    } else {
                        page.results = reply.items;
                        page.pages = reply.pages;
                        grid.positionViewAtBeginning();
                        page.status = reply.items.length ? "" : "No wallpapers found";
                    }
                } catch (_) {
                    page.status = requestError.text.trim() || page.provider + " returned an unreadable response";
                }
            }
        }
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 12
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            Layout.bottomMargin: 2

            Text {
                Layout.fillWidth: true
                text: page.provider + " wallpapers"
                font.family: GenesisTypography.family; font.styleName: GenesisTypography.styleName
                font.pixelSize: 17
                color: Colors.cfg.text
            }

            Text {
                visible: page.pages > 1
                text: "Page " + page.pageNumber + (page.provider === "Wallhaven" ? " / " + page.pages : "")
                font.family: GenesisTypography.family; font.styleName: GenesisTypography.styleName
                color: Colors.cfg.textSecondary
            }
        }

        RowLayout {
            Layout.fillWidth: true
            TextField {
                id: query
                Layout.fillWidth: true
                implicitHeight: 32
                leftPadding: 12
                placeholderText: "Search " + page.provider
                font.family: GenesisTypography.family; font.styleName: GenesisTypography.styleName
                color: Colors.cfg.text
                placeholderTextColor: Colors.cfg.textSecondary
                background: Rectangle {
                    radius: page.cornerRadius
                    color: page.controlSurface
                }
                onAccepted: searchButton.clicked()
            }
            Repeater {
                model: [["Any size", ""], ["1080p", "1920x1080"], ["2K", "2560x1440"], ["4K", "3840x2160"]]
                GenesisWallpaperButton { cornerRadius: page.cornerRadius; fillOpacity: page.fillOpacity;
                    required property var modelData
                    text: modelData[0]
                    selected: page.minimumResolution === modelData[1]
                    enabled: !page.busy
                    onClicked: {
                        page.minimumResolution = modelData[1];
                        page.search(1);
                    }
                }
            }
            GenesisWallpaperButton { cornerRadius: page.cornerRadius; fillOpacity: page.fillOpacity;
                id: searchButton
                text: "Search"
                font.family: GenesisTypography.family; font.styleName: GenesisTypography.styleName
                enabled: !page.busy
                onClicked: {
                    if (page.busy) return;
                    page.submittedQuery = query.text.trim();
                    page.search(1);
                }
            }
        }

        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            model: page.results
            cellWidth: width / Math.max(1, Math.min(4, Math.floor(width / 215)))
            cellHeight: cellWidth * 0.59

            delegate: Item {
                required property var modelData
                width: grid.cellWidth
                height: grid.cellHeight
                Button {
                    id: tile
                    anchors.fill: parent
                    anchors.margins: 6
                    enabled: !page.busy
                    text: modelData.resolution
                    background: Rectangle {
                        radius: page.cornerRadius
                        color: page.controlSurface
                        border.width: tile.hovered || tile.activeFocus ? 2 : 0
                        border.color: Colors.cfg.primary
                    }
                    padding: tile.hovered || tile.activeFocus ? 2 : 0
                    contentItem: Item {
                        clip: true
                        layer.enabled: page.cornerRadius > 0
                        layer.effect: MultiEffect {
                            maskEnabled: true
                            maskSource: thumbnailMask
                            autoPaddingEnabled: false
                        }
                        Rectangle {
                            id: thumbnailMask
                            anchors.fill: parent
                            radius: page.cornerRadius
                            visible: false
                            layer.enabled: true
                        }
                        Image {
                            anchors.fill: parent
                            source: modelData.thumb
                            asynchronous: true
                            fillMode: Image.PreserveAspectCrop
                        }
                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: caption.implicitHeight + 6
                            color: page.controlSurface
                            Text {
                                id: caption
                                anchors.centerIn: parent
                                text: tile.text
                                font.family: GenesisTypography.family; font.styleName: GenesisTypography.styleName
                                color: Colors.cfg.text
                            }
                        }
                    }
                    onClicked: {
                        page.status = "Downloading wallpaper…";
                        request.command = ["python3", page.helper, "download", modelData.id, page.folder];
                        request.running = true;
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Text {
                Layout.fillWidth: true
                text: page.status
                elide: Text.ElideRight
                font.family: GenesisTypography.family; font.styleName: GenesisTypography.styleName
                color: Colors.cfg.text
            }
            GenesisWallpaperButton { cornerRadius: page.cornerRadius; fillOpacity: page.fillOpacity; text: "Previous"; enabled: !page.busy && page.pageNumber > 1; onClicked: page.search(page.pageNumber - 1) }
            GenesisWallpaperButton { cornerRadius: page.cornerRadius; fillOpacity: page.fillOpacity; text: "Next"; enabled: !page.busy && page.pageNumber < page.pages; onClicked: page.search(page.pageNumber + 1) }
        }
    }
}
