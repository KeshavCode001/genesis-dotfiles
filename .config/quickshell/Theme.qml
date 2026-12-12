pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

QtObject {
    id: root

    property bool trailEnabled: true
    readonly property real trailLength: 0.18
    readonly property real trailWidth: 6
    readonly property real trailOpacity: 0.55

    function setTrailEnabled(enabled) {
        trailEnabled = enabled
        hubSaveTimer.restart()
    }

    property bool terminalDesktopActive: false
    property bool terminalKeymapNeedsSync: true
    property Timer terminalFocusRefresh: Timer {
        interval: 70
        running: true
        onTriggered: root.terminalFocusProbe.running = true
    }
    property Process terminalFocusProbe: Process {
        command: ["hyprctl", "-j", "activewindow"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const win = JSON.parse(text)
                    const active = win.class === "io.genesis.termos" && win.fullscreen === 2
                    const changed = root.terminalDesktopActive !== active
                    root.terminalDesktopActive = active
                    if (changed || root.terminalKeymapNeedsSync) {
                        root.terminalKeymapNeedsSync = false
                        root.updateTerminalKeymap()
                    }
                } catch (_) {}
            }
        }
    }

    function updateTerminalKeymap() {
        const mode = terminalDesktopActive ? "genesis-terminal" : "reset"
        Quickshell.execDetached(["hyprctl", "dispatch", 'hl.dsp.submap("' + mode + '")'])
    }

    property string themeType: "minimal"
    property var themeTypes: ({})
    property var themeOverrides: ({})
    readonly property var themeVariant: themeTypes[themeType]
        ? Object.assign({}, themeTypes[themeType], themeOverrides[themeType] ?? {}, themeType === "terminal" ? {radius: 0} : {}) : null
    readonly property real windowOpacity: themeOverrides[themeType]?.opacity ?? themeVariant?.opacity ?? 1

    function setWindowOpacity(value) {
        const opacity = Math.max(0.2, Math.min(1, value))
        themeOverrides = Object.assign({}, themeOverrides, {
            [themeType]: Object.assign({}, themeOverrides[themeType] ?? {}, {opacity: opacity})
        })
        windowStyleDirty = true
        saveHub()
    }

    function changePreset(values, save) {
        if (!themeVariant) return
        themeOverrides = Object.assign({}, themeOverrides, {
            [themeType]: Object.assign({}, themeOverrides[themeType] ?? {}, values)
        })
        if (save) {
            barThemeDirty = true
            saveHub()
        }
    }

    function setTerminalAnimations(values) {
        if (themeType !== "terminal") return
        changePreset(values, false)
        windowStyleDirty = true
        saveHub()
    }

    function resetPreset() {
        if (!themeVariant) return
        const next = Object.assign({}, themeOverrides)
        delete next[themeType]
        themeOverrides = next
        barThemeDirty = true
        saveHub()
    }
    readonly property int panelRadius: themeVariant?.radius ?? radius
    readonly property int presetShadow: themeType === "sekai" ? (themeVariant?.shadow ?? 5) : 0
    readonly property int panelStroke: themeVariant?.stroke ?? 1

    property FileView typesFile: FileView {
        path: Quickshell.shellPath("theme-types.json")
        onLoaded: root.themeTypes = JSON.parse(text())
    }

    function selectThemeType(value) {
        if (value === themeType) {
            if (value === "terminal") openTerminalDesktop()
            return
        }
        if (value !== "minimal" && !themeTypes[value]) return
        pendingTerminalDesktop = value === "terminal"
        barThemeEntry = value === "sekai" ? "enter-sekai" : value === "terminal" ? "enter-terminal" : "enter-minimal"
        themeType = value
        barThemeDirty = true
        hubSaveTimer.stop()
        saveHub()
    }

    property int radius: 10
    property real tiltStrength: 7
    property real settingsScale: 1.0
    property int shellAnimationFps: 144
    readonly property string fontFamily: "Monocraft"
    property string iconFont: "JetBrainsMono Nerd Font"
    property FontLoader tablerLoader: FontLoader {
    source: "file://" + Quickshell.env("HOME") + "/.config/quickshell/fonts/TablerIconsBar.ttf"
    onStatusChanged: console.log("[tabler] status:", status, "name:", name)
    }
    property string tablerFont: tablerLoader.name
    readonly property int animFast: 120
    readonly property int animMed: 220
    readonly property int animSlow: 380

    // ---- Global text sizes (px) ----
    readonly property int textSizeTitle: 18
    readonly property int textSizeSection: 15
    readonly property int textSizeGroup: 12
    readonly property int textSizeBody: 11
    readonly property int textSizeSmall: 10

    property real bgAlpha: 0.7
    readonly property real panelOpacity: ["terminal", "minimal"].includes(themeType) ? windowOpacity : bgAlpha

    // ---- Global border opacity (Hyprland window borders + Theme.accent) ----
    property real borderOpacity: 1.0

    // ---- Hyprland window border style ----
    property string hyprBorderStyle: "full"   // "full" | "corner"

    // ---- Background picture (rendered by BackgroundImage.qml) ----
    // All values are persisted to state/hub.json together with the other hub settings.
    property bool bgImageEnabled: false
    property string bgImagePath: ""           // absolute path or file:// URL
    property real bgImageOpacity: 1.0         // 0..1, overall picture opacity
    property real bgImageBlur: 0.0            // 0..1, 0 = sharp (blur pass is skipped entirely)
    property real bgImageFadeTop: 1.0         // 0..1, picture opacity at the top edge
    property real bgImageFadeBottom: 0.0      // 0..1, picture opacity at the bottom edge

    // file:// URL for the Image element ("" when no usable path is set).
    readonly property string bgImageSource: {
        const p = bgImagePath.trim()
        if (p === "") return ""
        if (p.indexOf("file://") === 0) return p
        if (p.charAt(0) !== "/") return ""
        return "file://" + encodeURI(p).replace(/#/g, "%23")
    }
    readonly property bool bgImageActive: bgImageEnabled && bgImageSource !== ""

    property color _bgBase: palette.bg || '#000000'
    property color bg: alpha(_bgBase, panelOpacity)
    property real imageOpacity: palette.imageOpacity !== undefined ? Math.max(0, Math.min(1, Number(palette.imageOpacity))) : 0.8
    property color text: palette.text || '#ffffff'
    property color textDim: palette.textDim || '#c2c2c2'
    property color danger: palette.danger || '#ff003c'

    // accentSolid = raw palette accent (full opacity). Use it where you need an
    // opaque accent (text, icons, Hyprland colour generation).
    // accent      = accentSolid * borderOpacity. This is what your components use
    // for borders, so the global border opacity slider affects all of them.
    property color accentSolid: palette.accent || '#ffffff'
    property color accent: alpha(accentSolid, borderOpacity)

    property color accent2: palette.accent2 || '#ffffff'
    property color border: palette.border || '#151515'
    property color bgPanel: themeType === "terminal"
        ? alpha(palette.bgPanel || '#050505', windowOpacity) : (palette.bgPanel || '#050505')
    property color bgCard: themeType === "terminal"
        ? alpha(palette.bgCard || '#0d0d0d', windowOpacity) : (palette.bgCard || '#0d0d0d')
    property color borderAccent: palette.borderAccent || '#2a2a2a'
    property color textFaint: palette.textFaint || '#4a4a4a'
    property color ok: palette.ok || '#00ff9c'
    property color trackBg: palette.trackBg || '#161616'

    // ---- Hub appearance settings (persisted to state/hub.json) ----
    property bool hideSettingsIcons: false

    readonly property var hubKeys: [
        "tiltStrength", "settingsScale", "shellAnimationFps", "bgAlpha", "radius", "hideSettingsIcons",
        "borderOpacity", "hyprBorderStyle",
        "bgImageEnabled", "bgImagePath", "bgImageOpacity", "bgImageBlur",
        "bgImageFadeTop", "bgImageFadeBottom"
    ]

    function setHub(key, value) {
        if (hubKeys.indexOf(key) < 0) return
        if (key === "radius") windowStyleDirty = true
        root[key] = value
        hubSaveTimer.restart()
    }

    function resetHub() {
        tiltStrength = 7
        settingsScale = 1.0
        bgAlpha = 0.7
        radius = 10
        windowStyleDirty = true
        borderOpacity = 1.0
        hyprBorderStyle = "full"
        hideSettingsIcons = false
        // The picture path is kept on purpose; only the look is reset.
        bgImageEnabled = false
        bgImageOpacity = 1.0
        bgImageBlur = 0.0
        bgImageFadeTop = 1.0
        bgImageFadeBottom = 0.0
        hubSaveTimer.restart()
    }

    function saveHub() {
        hubFile.setText(JSON.stringify({
            themeType: themeType,
            trailEnabled: trailEnabled,
            themeOverrides: themeOverrides,
            tiltStrength: tiltStrength,
            settingsScale: settingsScale,
            shellAnimationFps: shellAnimationFps,
            bgAlpha: bgAlpha,
            radius: radius,
            borderOpacity: borderOpacity,
            hyprBorderStyle: hyprBorderStyle,
            hideSettingsIcons: hideSettingsIcons,
            bgImageEnabled: bgImageEnabled,
            bgImagePath: bgImagePath,
            bgImageOpacity: bgImageOpacity,
            bgImageBlur: bgImageBlur,
            bgImageFadeTop: bgImageFadeTop,
            bgImageFadeBottom: bgImageFadeBottom
        }, null, 2))
    }

    // Keeps the background picture decoded in memory so panels show it instantly.
    // Same source + sourceSize as BackgroundImage.qml => shared pixmap cache entry.
    property Image bgImagePreload: Image {
        source: root.bgImageActive ? root.bgImageSource : ""
        asynchronous: true
        cache: true
        sourceSize.width: 1920
    }

    property Timer hubSaveTimer: Timer {
        interval: 300
        onTriggered: root.saveHub()
    }

    property Timer automaticAppearance: Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: Quickshell.execDetached(["python3",
            Quickshell.env("HOME") + "/.config/43pr/bin/theme.py", "update-auto-mode"])
    }

    function refreshQutebrowser() {
        Quickshell.execDetached(["sh", "-c",
            "hyprctl -j clients | jq -e 'any(.[]; .class | ascii_downcase | contains(\"qutebrowser\"))' >/dev/null "
            + "&& exec qutebrowser :config-source"])
    }

    function openTerminalDesktop() {
        Quickshell.execDetached(["bash", Quickshell.env("HOME") + "/.config/hypr/scripts/terminal-desktop.sh"])
    }

    property bool pendingTerminalDesktop: false
    property bool barThemeDirty: false
    property string barThemeEntry: ""
    property bool windowStyleDirty: false
    property string browserTheme: ""

    property FileView hubFile: FileView {
        path: Quickshell.env("HOME") + "/.config/quickshell/state/hub.json"
        printErrors: false
        onSaved: {
            if (root.pendingTerminalDesktop) {
                root.pendingTerminalDesktop = false
                root.openTerminalDesktop()
            }
            if (root.windowStyleDirty) {
                root.windowStyleDirty = false
                Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/waybar/configure.py", "window-style"])
            }
            if (!root.barThemeDirty) return
            root.barThemeDirty = false
            if (root.browserTheme !== root.themeType) {
                root.browserTheme = root.themeType
                root.refreshQutebrowser()
            }
            const mode = root.barThemeEntry || "refresh"
            root.barThemeEntry = ""
            Quickshell.execDetached(["sh", "-c", 'python3 "$HOME/.config/waybar/configure.py" "$1"; exec python3 "$HOME/.config/43pr/bin/theme.py" apply', "waybar-theme", mode])
        }
        // live reload: a restored profile (or any external edit) updates the hub at once
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const s = JSON.parse(text())
                root.trailEnabled = s.trailEnabled !== false
                root.themeOverrides = s.themeOverrides ?? ({})
                root.themeType = ["sekai", "terminal"].includes(s.themeType) ? s.themeType : "minimal"
                const clamp01 = v => Math.max(0, Math.min(1, v))
                if (typeof s.tiltStrength === "number") root.tiltStrength = Math.max(0, Math.min(15, s.tiltStrength))
                if (Number.isFinite(s.shellAnimationFps)) root.shellAnimationFps = Math.round(Math.max(30, Math.min(144, s.shellAnimationFps)))
                if (typeof s.settingsScale === "number") root.settingsScale = Math.max(0.6, Math.min(1.2, s.settingsScale))
                if (typeof s.bgAlpha === "number") root.bgAlpha = Math.max(0, Math.min(1, s.bgAlpha))
                if (typeof s.radius === "number") root.radius = Math.round(Math.max(0, Math.min(50, s.radius)))
                if (typeof s.borderOpacity === "number") root.borderOpacity = Math.max(0.1, Math.min(1, s.borderOpacity))
                if (s.hyprBorderStyle === "full" || s.hyprBorderStyle === "corner") root.hyprBorderStyle = s.hyprBorderStyle
                if (typeof s.hideSettingsIcons === "boolean") root.hideSettingsIcons = s.hideSettingsIcons
                if (typeof s.bgImageEnabled === "boolean") root.bgImageEnabled = s.bgImageEnabled
                if (typeof s.bgImagePath === "string") root.bgImagePath = s.bgImagePath
                if (typeof s.bgImageOpacity === "number") root.bgImageOpacity = clamp01(s.bgImageOpacity)
                if (typeof s.bgImageBlur === "number") root.bgImageBlur = clamp01(s.bgImageBlur)
                if (typeof s.bgImageFadeTop === "number") root.bgImageFadeTop = clamp01(s.bgImageFadeTop)
                if (typeof s.bgImageFadeBottom === "number") root.bgImageFadeBottom = clamp01(s.bgImageFadeBottom)
            } catch (e) {
                console.warn("Theme.qml: malformed hub.json: " + e)
            }
            root.hubReady = true
            root.borderTimer.restart()
        }
        onLoadFailed: error => {
            root.hubReady = true
            root.borderTimer.restart()
        }
    }

    // `qs ipc call theme setBgAlpha 0.8` updates every component that uses Theme.bg, live,
    // and saves the value to hub.json (so the Hub page slider stays in sync).
    // `qs ipc call theme setBorderOpacity 0.6` does the same for border opacity.
    // `qs ipc call theme setSettingsScale 0.8` scales the settings window.
    // `qs ipc call theme setBgImage /path/to/pic.jpg` sets the picture and turns it on.
    // `qs ipc call theme setBgImageEnabled false` turns the picture off.
    property IpcHandler ipc: IpcHandler {
        target: "theme"
        function setBgAlpha(value: real): void {
            root.setHub("bgAlpha", Math.max(0, Math.min(1, value)))
        }
        function setBorderStyle(style: string): void {
            if (style === "full" || style === "corner") root.setHub("hyprBorderStyle", style)
        }
        function setBorderOpacity(value: real): void {
            root.setHub("borderOpacity", Math.max(0.1, Math.min(1, value)))
        }
        function setSettingsScale(value: real): void {
            root.setHub("settingsScale", Math.max(0.6, Math.min(1.2, value)))
        }
        function setBgImage(path: string): void {
            root.setHub("bgImagePath", path)
            root.setHub("bgImageEnabled", path.trim() !== "")
        }
        function setBgImageEnabled(on: bool): void {
            root.setHub("bgImageEnabled", on)
        }
        function themeTypeName(): string { return root.themeType }
        function terminalSessionActive(): bool { return root.terminalDesktopActive }
        function setThemeType(value: string): void { root.selectThemeType(value) }
        function pickWindowOpacity(percent: int, syncHub: int): void {
            const value = percent / 100
            if (syncHub === 1) root.bgAlpha = Math.max(0, Math.min(1, value))
            root.setWindowOpacity(value)
        }

        function reloadHub(): void {
            hubFile.reload()
        }
    }

    // ------------------------------------------------------------------
    // Hyprland window border colours
    // Lives here (not in a settings page) so it runs whenever the palette,
    // opacity or style changes, even if the settings window was never opened.
    // ------------------------------------------------------------------
    property bool hubReady: false
    property bool paletteReady: false
    property double lastApplyMs: 0
    readonly property string stateDir: Quickshell.env("HOME") + "/.config/quickshell/state"

    onAccentSolidChanged: borderTimer.restart()
    onAccent2Changed: borderTimer.restart()
    onThemeTypeChanged: borderTimer.restart()
    onBorderChanged: borderTimer.restart()
    onBorderOpacityChanged: borderTimer.restart()
    onHyprBorderStyleChanged: borderTimer.restart()

    function _hex2(v) {
        const h = Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16)
        return h.length < 2 ? "0" + h : h
    }

    function _hypr(c, a) {
        return "rgba(" + _hex2(c.r) + _hex2(c.g) + _hex2(c.b) + _hex2(a) + ")"
    }

    // Lua expression for one border colour.
    // "corner": 45deg gradient, solid at top-left / bottom-right, transparent between.
    function _borderLua(c) {
        const on = "\"" + _hypr(c, borderOpacity) + "\""
        if (hyprBorderStyle === "corner") {
            const off = "\"" + _hypr(c, 0) + "\""
            return "{ colors = { " + [on, on, off, off, off, on, on].join(", ") + " }, angle = 45 }"
        }
        return on
    }

    function borderLua() {
        if (themeType === "sekai") {
            const primary = "\"" + _hypr(accentSolid, borderOpacity) + "\""
            const secondary = "\"" + _hypr(accent2, borderOpacity) + "\""
            const muted = "\"" + _hypr(accentSolid, borderOpacity * 0.85) + "\""
            return "hl.config({ general = { col = { active_border = { colors = { "
                + primary + ", " + secondary + " }, angle = 45 }, inactive_border = "
                + muted + " } }, decoration = { shadow = { color = " + secondary
                + ", color_inactive = " + muted + " } } })"
        }
        return "hl.config({ general = { col = { active_border = " + _borderLua(accentSolid)
            + ", inactive_border = " + _borderLua(border) + " } } })"
    }

    function applyBorders() {
        if (!hubReady || !paletteReady) return
        if (borderApply.running) { borderTimer.restart(); return }
        lastApplyMs = Date.now()
        const lua = borderLua()
        borderFile.setText("-- generated by Theme.qml (border colours)\n" + lua + "\n")
        borderApply.command = ["sh", "-c", "hyprctl eval '" + lua + "'"]
        borderApply.running = true
    }

    // Hyprland drops hyprctl-eval'd settings on every config reload (the colour
    // generator / preset switcher usually triggers one), which resets borders to
    // the default white. Re-apply whenever a reload finishes.
    property Connections hyprEvents: Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["activewindow", "activewindowv2", "fullscreen", "configreloaded"].includes(event.name))
                root.terminalFocusRefresh.restart()
            if (event.name === "configreloaded")
                root.terminalKeymapNeedsSync = true
            if (event.name === "configreloaded" && Date.now() - root.lastApplyMs > 500)
                root.borderTimer.restart()
        }
    }

    property Timer borderTimer: Timer {
        interval: 150
        onTriggered: root.applyBorders()
    }
    property Timer settleTimer: Timer {
        interval: 1000
        onTriggered: root.applyBorders()
    }
    property Process mkStateDir: Process {
        command: ["mkdir", "-p", root.stateDir]
        running: true
    }

    // Load this from hyprland.lua after look.lua so colours survive reloads/reboots.
    property FileView borderFile: FileView {
        path: root.stateDir + "/border.lua"
        preload: false   // write-only
    }

    property Process borderApply: Process {
        stderr: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) console.warn("[border] hyprctl error:", text.trim())
        }
    }

    function alpha(c, a) {
        return Qt.rgba(c.r, c.g, c.b, a)
    }

    property var basePalette: ({})
    readonly property var palette: basePalette

    property FileView themeFile: FileView {
        path: Qt.resolvedUrl(Quickshell.env("HOME") + "/.cache/43pr/quickshell-theme.json")
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                root.basePalette = JSON.parse(text())
                root.paletteReady = true
            } catch (e) {
                console.warn("Theme.qml: malformed quickshell-theme.json: " + e)
            }
            root.borderTimer.restart()
            root.settleTimer.restart()   // <-- added
        }
    }
}
