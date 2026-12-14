import QtQuick
import QtQuick.Controls
import "../"

ScrollView {
    id: page
    property var dockState: null
    contentWidth: availableWidth
    clip: true

    Column {
        width: page.availableWidth - 8
        spacing: 10

        BarPage.SectionTitle { text: "DOCK" }

        BarPage.Card {
            BarPage.GroupLabel { text: "VISIBILITY & PLACEMENT" }
            BarPage.BarChoice {
                label: "SHOW DOCK"
                options: ["off", "on"]
                current: page.dockState?.options.enabled ? "on" : "off"
                onPicked: value => page.dockState?.setOption("enabled", value === "on")
            }
            BarPage.BarChoice {
                label: "SCREEN EDGE"
                options: ["bottom", "top", "left", "right"]
                current: page.dockState?.options.edge ?? "bottom"
                onPicked: value => page.dockState?.setOption("edge", value)
            }
            BarPage.BarChoice {
                label: "WINDOW SPACE"
                options: ["overlay", "reserve"]
                current: page.dockState?.options.reserve ? "reserve" : "overlay"
                onPicked: value => page.dockState?.setOption("reserve", value === "reserve")
            }
            BarPage.BarChoice {
                label: "RUNNING APPLICATIONS"
                options: ["hide", "show"]
                current: page.dockState?.options.running ? "show" : "hide"
                onPicked: value => page.dockState?.setOption("running", value === "show")
            }
        }

        BarPage.Card {
            BarPage.GroupLabel { text: "APPEARANCE" }
            BarPage.BarSlider {
                label: "ICON SIZE"
                from: 20; to: 64; step: 2; unit: " px"
                value: page.dockState?.options.size ?? 36
                onCommitted: value => page.dockState?.setOption("size", value)
            }
            BarPage.BarChoice {
                label: "APP NAMES"
                options: ["off", "on"]
                current: page.dockState?.options.labels ? "on" : "off"
                onPicked: value => page.dockState?.setOption("labels", value === "on")
            }
            BarPage.BarChoice {
                label: "ICON COLORS"
                options: ["original", "matugen"]
                current: page.dockState?.options.tintIcons ? "matugen" : "original"
                onPicked: value => page.dockState?.setOption("tintIcons", value === "matugen")
            }
            BarPage.BarChoice {
                label: "OPACITY"
                options: ["follow", "custom"]
                current: (page.dockState?.options.opacity ?? -1) < 0 ? "follow" : "custom"
                onPicked: value => page.dockState?.setOption("opacity", value === "follow" ? -1 : 80)
            }
            BarPage.BarSlider {
                visible: (page.dockState?.options.opacity ?? -1) >= 0
                label: "CUSTOM OPACITY"
                from: 20; to: 100; step: 5; unit: "%"
                value: Math.max(20, page.dockState?.options.opacity ?? 80)
                onCommitted: value => page.dockState?.setOption("opacity", value)
            }
        }

        BarPage.Card {
            BarPage.GroupLabel { text: "PINNED APPLICATIONS" }
            BarPage.Note { text: "Enter desktop app IDs in dock order, separated by commas." }
            TextField {
                id: pins
                width: parent.width
                text: page.dockState?.options.pins ?? ""
                color: Theme.text
                selectByMouse: true
                font.family: Theme.fontFamily; font.weight: Theme.fontWeight
                onAccepted: page.dockState?.setOption("pins", text)
                background: Rectangle { color: Theme.alpha(Theme.bg, 0.6); border.color: Theme.border }
            }
            BarPage.BarChoice {
                label: "PINS"
                options: ["save", "reset"]
                onPicked: value => {
                    if (value === "reset") {
                        page.dockState?.reset()
                        pins.text = page.dockState?.options.pins ?? ""
                    } else page.dockState?.setOption("pins", pins.text)
                }
            }
        }
    }
}
