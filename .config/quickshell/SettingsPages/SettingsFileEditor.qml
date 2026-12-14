import QtQuick
import QtQuick.Controls
import Quickshell.Io
import "../"
import "../OsdOptions.js" as OsdOptions

Column {
    id: root
    required property string path
    property var fields: []
    property var draft: ({})
    property string savedText: ""
    property string pendingText: ""
    property string status: ""
    property bool ready: false
    property bool conflict: false
    property bool dirty: false
    readonly property bool saving: pendingText !== ""
    readonly property var limits: path.endsWith("/mediaosd-state.json")
        ? OsdOptions.media(Theme.bg.a ?? 1, Theme.bgAlpha ?? 1)
        : path.endsWith("/screenshotosd-state.json") ? OsdOptions.screenshot() : ({})
    spacing: 10

    function fieldLabel(key) {
        return key.replace(/([a-z0-9])([A-Z])/g, "$1 $2")
            .replace(/[_-]/g, " ").replace(/^./, char => char.toUpperCase());
    }

    function collect(value, keys, label, result) {
        if (value !== null && typeof value === "object") {
            Object.keys(value).forEach(key => {
                const name = Array.isArray(value) ? String(Number(key) + 1) : fieldLabel(key);
                collect(value[key], keys.concat(key), label ? label + " / " + name : name, result);
            });
        } else if (value !== null) {
            if (typeof value === "string" && /^[{[]/.test(value.trim())) {
                try {
                    const structured = JSON.parse(value);
                    if (structured && typeof structured === "object") return;
                } catch (_) {}
            }
            result.push({keys, label, value});
        }
    }

    function accept(text) {
        try {
            const value = JSON.parse(text);
            if (!value || Array.isArray(value) || typeof value !== "object")
                throw new Error("Settings must contain an object.");
            const next = [];
            collect(value, [], "", next);
            savedText = text;
            draft = value;
            fields = next;
            ready = true;
            dirty = false;
            conflict = false;
            status = next.length ? "" : "This component has no saved options yet.";
        } catch (error) {
            ready = false;
            status = "Could not read settings. " + error.message;
        }
    }

    function change(keys, value) {
        let target = draft;
        for (const key of keys.slice(0, -1)) target = target[key];
        const key = keys[keys.length - 1];
        if (target[key] === value) return;
        target[key] = value;
        dirty = JSON.stringify(draft) !== JSON.stringify(JSON.parse(savedText));
        if (!conflict) status = "";
    }

    FileView {
        id: file
        path: root.path
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            const data = text();
            if (!root.dirty) root.accept(data);
            else if (!root.saving && data !== root.savedText) {
                root.conflict = true;
                root.status = "Settings changed elsewhere. Reload before saving.";
            }
        }
        onLoadFailed: {
            root.ready = false;
            root.status = "Open and configure this component once to create its settings.";
        }
        onSaved: {
            root.accept(root.pendingText);
            root.pendingText = "";
            root.status = "Saved. Some changes take effect when the component reloads.";
        }
        onSaveFailed: {
            root.pendingText = "";
            root.status = "Could not save the settings.";
        }
    }

    Repeater {
        model: root.ready ? root.fields : []
        delegate: Loader {
            id: row
            required property var modelData
            readonly property var spec: modelData.keys.length === 1 ? root.limits[modelData.keys[0]] : null
            width: root.width
            enabled: !root.saving
            sourceComponent: spec ? slider : typeof modelData.value === "boolean" ? toggle : field

            Component {
                id: slider
                BarPage.BarSlider {
                    label: row.modelData.label.toUpperCase()
                    from: row.spec.min
                    to: row.spec.max
                    step: row.spec.step
                    unit: row.spec.unit.trim() === "s" ? " s" : row.spec.unit
                    displayScale: row.spec.unit.trim() === "s" ? 0.001 : 1
                    decimals: displayScale === 1 ? 0 : 2
                    value: row.modelData.value
                    onMoved: v => value = v
                    onCommitted: v => root.change(row.modelData.keys, v)
                }
            }
            Component {
                id: toggle
                BarPage.BarChoice {
                    label: row.modelData.label.toUpperCase()
                    options: ["off", "on"]
                    current: row.modelData.value ? "on" : "off"
                    onPicked: v => {
                        current = v;
                        root.change(row.modelData.keys, v === "on");
                    }
                }
            }
            Component {
                id: field
                Column {
                    spacing: 3
                    BarPage.GroupLabel { text: row.modelData.label.toUpperCase() }
                    BarPage.SettingField {
                        width: parent.width
                        readonly property bool numeric: typeof row.modelData.value === "number"
                        text: numeric ? String(Number(row.modelData.value.toFixed(4))) : String(row.modelData.value)
                        Accessible.name: row.modelData.label
                        inputMethodHints: numeric ? Qt.ImhFormattedNumbersOnly : Qt.ImhNone
                        onTextEdited: {
                            const value = numeric ? Number(text) : text;
                            if (!numeric || (text.trim() && Number.isFinite(value)))
                                root.change(row.modelData.keys, value);
                        }
                        onEditingFinished: {
                            if (!numeric || (text.trim() && Number.isFinite(Number(text)))) return;
                            let previous = root.draft;
                            for (const key of row.modelData.keys) previous = previous[key];
                            text = String(previous);
                        }
                    }
                }
            }
        }
    }

    Row {
        spacing: 8
        BarPage.SmallButton {
            label: "Save settings"
            width: 140
            buttonEnabled: root.ready && root.dirty && !root.conflict && !root.saving
            onClicked: {
                root.pendingText = JSON.stringify(root.draft, null, 2) + "\n";
                file.setText(root.pendingText);
            }
        }
        BarPage.SmallButton {
            label: "Reload settings"
            width: 150
            buttonEnabled: root.ready && !root.saving
            onClicked: {
                root.dirty = false;
                file.reload();
            }
        }
    }
    Label {
        width: parent.width
        text: root.status
        visible: text.length > 0
        color: Theme.text
        font.family: Theme.fontFamily; font.weight: Theme.fontWeight
        wrapMode: Text.Wrap
    }
}
