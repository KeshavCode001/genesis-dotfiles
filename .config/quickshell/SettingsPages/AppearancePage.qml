import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import "../"

Item {
    id: page
    signal templatesRequested()

    property real marginLeft: 0
    property real marginRight: 10
    property real marginTop: 0
    property real marginBottom: 0
    property real labelWidth: 200   // kept for compatibility with callers; no longer used internally

    // ---- Hub slider ranges ----
    readonly property real opacityMin: 0
    readonly property real opacityMax: 1.0
    readonly property real tiltMin: 0
    readonly property real tiltMax: 15
    readonly property real scaleMin: 0.6
    readonly property real scaleMax: 1.2
    readonly property real radiusMin: 0
    readonly property real radiusMax: 35
    // Border opacity stops at 10% so borders can't vanish completely by accident
    readonly property real borderOpacityMin: 0.1
    readonly property real borderOpacityMax: 1.0
    readonly property real blurAlphaCap: Math.max(0, round2(Theme.bgAlpha - 0.05))
    readonly property real effectiveBlurAlpha: Math.min(look.blurLayerAlpha, blurAlphaCap)

    function clamp01(v) { return Math.max(0, Math.min(1, v)) }
    function round2(v) { return Math.round(v * 100) / 100 }

    // ---- Performance state ----
    property string animationMode: "auto"     // "auto" | "on" | "off"
    property int lowBatteryPercent: 20
    property string effectsLevel: "moderate"   // "off" | "moderate" | "high"
    // When false, opacity.sh leaves the Quickshell components alone (read by the script)
    property bool qsOpacityFollow: true
    property string lastLua: ""

    // Battery + power profile come from UPower / power-profiles-daemon over D-Bus (event-driven).
    readonly property bool hasBattery: UPower.displayDevice.ready && UPower.displayDevice.isLaptopBattery
    // UPowerDevice.percentage is documented as energy / energyCapacity, i.e. 0..1.
    readonly property int batteryPercent: hasBattery ? Math.round(UPower.displayDevice.percentage * 100) : 0
    readonly property string batteryStatus: hasBattery ? UPowerDeviceState.toString(UPower.displayDevice.state) : ""

    function profileId(p) {
        if (p === PowerProfile.PowerSaver) return "power-saver"
        if (p === PowerProfile.Performance) return "performance"
        return "balanced"
    }

    readonly property string currentProfile: profileId(PowerProfiles.profile)
    readonly property var availableProfiles: PowerProfiles.hasPerformanceProfile
        ? ["power-saver", "balanced", "performance"]
        : ["power-saver", "balanced"]

    // ---- Persistence guards ----
    // Nothing is applied or written until the saved settings have been read,
    // so defaults can never overwrite what is on disk.
    property bool settingsReady: false
    property string lastSavedJson: ""
    property int lastSyncedWindowRadius: -1
    property string lastSavedLua: ""

    // ---- Look & feel state (mirrors look.lua) ----
    readonly property var lookDefaults: ({
        expandUndersized: false,
        gapsIn: 4,
        gapsTop: 5,
        gapsRight: 8,
        gapsBottom: 8,
        gapsLeft: 8,
        borderSize: 0,
        resizeOnBorder: true,
        allowTearing: false,
        layout: "dwindle",
        rounding: 8,
        blurSize: 4,
        blurPasses: 1,
        blurVibrancy: 0.2,
        // Extra base blur options (defaults match Hyprland's own defaults,
        // so nothing changes until you touch them).
        blurNoise: 0.0117,
        blurContrast: 0.8916,
        blurBrightness: 1.0,
        blurVibrancyDarkness: 0.0,
        blurIgnoreOpacity: true,
        blurNewOptimizations: true,
        blurSpecial: false,
        blurPopups: false,
        blurVariant: "kawase",
        blurProportional: false,
        // Per-variant options, keyed "variant.option" (e.g. "drops.speed").
        // Missing keys fall back to the defaults in variantSpecs.
        blurOpts: {},
        blurLayers: true,
        blurLayerAlpha: 0.1,
        shadowRange: 4,
        shadowPower: 3,
        speedWindows: 5,
        speedBorder: 5,
        speedFade: 4,
        speedWorkspaces: 6,
        workspaceStyle: "slidefadevert"
    })
    property var look: Object.assign({}, lookDefaults)

    readonly property string stateDir: Quickshell.env("HOME") + "/.config/quickshell/state"
    readonly property bool lowPower: currentProfile === "power-saver"
        || (hasBattery && batteryStatus === "Discharging" && batteryPercent <= lowBatteryPercent)
    readonly property bool animationsEnabled: animationMode === "on" || (animationMode === "auto" && !lowPower)

    // Option lists (ids) + display labels, used by BarChoice
    readonly property var animationOptions: ["off", "auto", "on"]
    readonly property var effectsOptions: ["off", "moderate", "high"]
    readonly property var profileOptions: ["power-saver", "balanced", "performance"]
    readonly property var layoutOptions: ["dwindle", "scrolling", "master"]
    readonly property var borderStyleOptions: ["full", "corner"]

    property var motionDraft: ({})
    property var motionPresets: ({})
    readonly property bool terminalAnimations: Theme.themeType === "terminal"
    readonly property string motionKey: terminalAnimations ? "terminalMotion" : "motion"
    readonly property var motionOverrides: Theme.themeOverrides[Theme.themeType] ?? ({})
    readonly property string motionPolicy: motionOverrides.motionPolicy ?? "auto"
    readonly property var motion: Object.assign({}, motionPresets[Theme.themeType] ?? {},
                                                motionOverrides[motionKey] ?? {}, motionDraft)
    readonly property var windowMotionStyles: ["slide", "slide bottom", "slide top", "slide left", "slide right", "popin", "gnomed"]
    readonly property var workspaceMotionStyles: ["slide", "slidefade", "slidevert", "slidefadevert", "fade"]
    readonly property var layerMotionStyles: ["fade", "slide", "slide bottom", "slide top", "slide left", "slide right", "popin"]

    FileView {
        path: Quickshell.shellPath("motion-presets.json")
        onLoaded: page.motionPresets = JSON.parse(text())
    }
    Connections {
        target: Theme
        function onThemeTypeChanged() { page.motionDraft = ({}) }
    }

    function saveMotion(key, value, extra = {}) {
        const controls = Object.assign({}, motionOverrides[motionKey] ?? {}, {[key]: value}, extra)
        motionDraft = ({})
        Theme.setMotionOptions({[motionKey]: controls})
    }

    readonly property var profileLabels: ({ "power-saver": "POWER SAVER", balanced: "BALANCED", performance: "PERFORMANCE" })

    // Profiles the system can't provide are shown dimmed instead of hidden
    readonly property var unavailableProfiles: profileOptions.filter(p => availableProfiles.indexOf(p) < 0)

    // ------------------------------------------------------------------
    // Blur variants (Hyprland 0.57+)
    //
    // Ranges and defaults come from the Hyprland wiki (config-options, decoration.blur.*).
    // Colors are stored as "#rrggbbaa" (alpha last, like the wiki defaults).
    // A color spec with fmt: "argb" is written to Lua as a 0xAARRGGBB integer literal
    // instead of a string (used by acrylic.tint).
    // ------------------------------------------------------------------

    readonly property var blurVariantOptions: [
        "kawase", "acrylic", "aurora", "drops", "frost",
        "haze", "heat_shimmer", "ripple", "water"
    ]
    readonly property var blurVariantLabels: ({
        kawase: "KAWASE", acrylic: "ACRYLIC", aurora: "AURORA", drops: "DROPS",
        frost: "FROST", haze: "HAZE", heat_shimmer: "HEAT SHIMMER",
        ripple: "RIPPLE", water: "WATER"
    })
    readonly property var variantNotes: ({
        kawase: "Default Hyprland blur. Uses SIZE, PASSES and VIBRANCY above.",
        acrylic: "Frosted acrylic glass with refraction and a colour tint. Still uses the base blur options above.",
        aurora: "Aurora-like light streaks. Animated; speed 0 freezes it.",
        drops: "Rain on a window pane. Animated; speed 0 disables the animation.",
        frost: "Cracked ice. No extra options.",
        haze: "A diffused, pearlescent effect.",
        heat_shimmer: "A small shimmer with aberration. Animated; speed 0 disables it.",
        ripple: "Ripple on click. Reacts to clicks only.",
        water: "Ripple on a heightmap. Reacts to clicks and drags; each click keeps blurred surfaces redrawing for about 12 s."
    })

    // type "float" -> BarSlider, type "color" -> HexInput.
    // dec = decimals shown on the slider, unit = suffix.
    readonly property var variantSpecs: ({
        kawase: [],
        frost: [],
        acrylic: [
            { key: "aberration", label: "ABERRATION", type: "float", from: 0, to: 0.5, step: 0.01, dec: 2, unit: "", def: 0.04 },
            { key: "bulb",       label: "BULB",       type: "float", from: 0, to: 200, step: 1,    dec: 0, unit: "", def: 48 },
            { key: "clarity",    label: "CLARITY",    type: "float", from: 0, to: 1,   step: 0.01, dec: 2, unit: "", def: 0.82 },
            { key: "refraction", label: "REFRACTION", type: "float", from: 0, to: 100, step: 1,    dec: 0, unit: "", def: 24 },
            // Stored as #rrggbbaa; written to Lua as 0xAARRGGBB (0x20FFFFFF = #ffffff20)
            { key: "tint", label: "TINT (RRGGBBAA)", type: "color", fmt: "argb", def: "#ffffff20" }
        ],
        aurora: [
            { key: "speed",     label: "SPEED",     type: "float", from: 0, to: 10, step: 0.1,  dec: 1, unit: "", def: 1.0 },
            { key: "intensity", label: "INTENSITY", type: "float", from: 0, to: 1,  step: 0.01, dec: 2, unit: "", def: 0.35 },
            { key: "color1",    label: "COLOR 1 (RRGGBBAA)", type: "color", def: "#29f0a0ff" },
            { key: "color2",    label: "COLOR 2 (RRGGBBAA)", type: "color", def: "#7a4dffff" }
        ],
        drops: [
            { key: "speed", label: "SPEED", type: "float", from: 0, to: 10, step: 0.1, dec: 1, unit: "", def: 3.0 }
        ],
        haze: [
            { key: "intensity",   label: "INTENSITY",   type: "float", from: 0, to: 1, step: 0.01, dec: 2, unit: "", def: 0.35 },
            { key: "iridescence", label: "IRIDESCENCE", type: "float", from: 0, to: 1, step: 0.01, dec: 2, unit: "", def: 0.7 }
        ],
        heat_shimmer: [
            { key: "speed", label: "SPEED", type: "float", from: 0, to: 10, step: 0.1, dec: 1, unit: "", def: 1.0 }
        ],
        ripple: [
            { key: "strength", label: "STRENGTH", type: "float", from: 0,    to: 32,   step: 1,    dec: 0, unit: " px", def: 30 },
            { key: "radius",   label: "RADIUS",   type: "float", from: 1,    to: 1000, step: 1,    dec: 0, unit: " px", def: 400 },
            { key: "width",    label: "WAVE WIDTH", type: "float", from: 1,  to: 200,  step: 1,    dec: 0, unit: " px", def: 32 },
            { key: "duration", label: "DURATION", type: "float", from: 0.05, to: 5,    step: 0.05, dec: 2, unit: " s",  def: 0.45 }
        ],
        water: [
            { key: "strength", label: "STRENGTH", type: "float", from: 0,   to: 32,   step: 1,    dec: 0, unit: " px", def: 32 },
            { key: "radius",   label: "RADIUS",   type: "float", from: 1,   to: 1000, step: 1,    dec: 0, unit: " px", def: 20 },
            { key: "speed",    label: "SPEED",    type: "float", from: 0,   to: 10,   step: 0.01, dec: 2, unit: "",    def: 0.76 },
            { key: "damping",  label: "DAMPING",  type: "float", from: 0,   to: 1,    step: 0.01, dec: 2, unit: "",    def: 0.95 },
            { key: "duration", label: "DURATION", type: "float", from: 0.5, to: 60,   step: 0.5,  dec: 1, unit: " s",  def: 12 }
        ]
    })

    readonly property var sliderSpecs: (variantSpecs[look.blurVariant] || []).filter(s => s.type !== "color")
    readonly property var colorSpecs: (variantSpecs[look.blurVariant] || []).filter(s => s.type === "color")

    function optKey(variant, key) { return variant + "." + key }

    function optValue(variant, spec) {
        const o = look.blurOpts
        const k = optKey(variant, spec.key)
        return (o && o[k] !== undefined) ? o[k] : spec.def
    }

    // "#rrggbbaa" -> Lua integer literal "0xAARRGGBB"
    function argbLiteral(h) {
        const s = (typeof h === "string" && h.length === 9) ? h : "#ffffffff"
        return "0x" + (s.substring(7, 9) + s.substring(1, 7)).toUpperCase()
    }

    // Lua sub-table for the active variant, or null when it has no options.
    function variantTable(variant) {
        const specs = variantSpecs[variant]
        if (!specs || specs.length === 0) return null
        const t = {}
        for (let i = 0; i < specs.length; i++) {
            const v = optValue(variant, specs[i])
            // { __lua: "..." } is emitted verbatim by luaValue (no quotes)
            t[specs[i].key] = specs[i].fmt === "argb" ? { __lua: argbLiteral(v) } : v
        }
        return t
    }

    // "14EEF5FF", "#14eef5", "0x14eef5ff" -> "#14eef5ff" (6 digits get full alpha). "" if invalid.
    function normalizeHex(raw) {
        let s = String(raw).trim().replace(/^#/, "").replace(/^0x/i, "")
        if (/^[0-9a-fA-F]{6}$/.test(s)) s += "ff"
        return /^[0-9a-fA-F]{8}$/.test(s) ? "#" + s.toLowerCase() : ""
    }

    // "#rrggbbaa" -> Qt's "#aarrggbb" for the swatch
    function hexToQt(h) {
        return (typeof h === "string" && h.length === 9) ? "#" + h.substring(7, 9) + h.substring(1, 7) : "#00000000"
    }

    // ------------------------------------------------------------------
    // Lua generation
    // ------------------------------------------------------------------

    function luaString(value) { return String(value).replace(/\\/g, "\\\\").replace(/"/g, "\\\"") }

    function luaKey(key) {
        return /^[A-Za-z_][A-Za-z0-9_]*$/.test(key) ? key : "[\"" + luaString(key) + "\"]"
    }

    function luaValue(value, depth) {
        if (typeof value === "boolean") return value ? "true" : "false"
        if (typeof value === "number") return String(Number(value.toFixed(4)))
        if (Array.isArray(value)) {
            const items = []
            for (let i = 0; i < value.length; i++) items.push(luaValue(value[i], depth + 1))
            return "{ " + items.join(", ") + " }"
        }
        // Raw Lua literal, e.g. 0x20FFFFFF
        if (typeof value === "object" && value !== null && value.__lua !== undefined) return String(value.__lua)
        if (typeof value === "object" && value !== null) return luaTable(value, depth)
        return "\"" + luaString(value) + "\""
    }

    function luaTable(obj, depth) {
        const pad = "    ".repeat(depth + 1)
        const end = "    ".repeat(depth)
        const keys = Object.keys(obj)
        const parts = []
        for (let i = 0; i < keys.length; i++)
            parts.push(pad + luaKey(keys[i]) + " = " + luaValue(obj[keys[i]], depth + 1) + ",")
        return "{\n" + parts.join("\n") + "\n" + end + "}"
    }

    function animLine(leaf, speed, bezier, style) {
        let s = "hl.animation({ leaf = \"" + leaf + "\", enabled = true, speed = " + speed
            + ", bezier = \"" + bezier + "\""
        if (style) s += ", style = \"" + style + "\""
        return s + " })"
    }

    function lookStatements(live) {
        const l = look
        const fxOn = effectsLevel !== "off" && (!live || Theme.themeType !== "terminal")
        const high = effectsLevel === "high"

        // Blur table: base options + variant (+ the active variant's own options).
        const blur = {
            enabled: true,
            size: high ? l.blurSize + 4 : l.blurSize,
            passes: high ? l.blurPasses + 1 : l.blurPasses,
            noise: l.blurNoise,
            contrast: l.blurContrast,
            brightness: l.blurBrightness,
            vibrancy: l.blurVibrancy,
            vibrancy_darkness: l.blurVibrancyDarkness,
            ignore_opacity: l.blurIgnoreOpacity,
            new_optimizations: l.blurNewOptimizations,
            special: l.blurSpecial,
            popups: l.blurPopups,
            variant: l.blurVariant,
            proportional: l.blurProportional
        }
        const vt = variantTable(l.blurVariant)
        if (vt) blur[l.blurVariant] = vt

        const cfg = {
            general: {
                gaps_in: l.gapsIn,
                gaps_out: { top: l.gapsTop, right: l.gapsRight, bottom: l.gapsBottom, left: l.gapsLeft },
                border_size: live && Theme.themeType === "sekai" ? Theme.panelStroke : l.borderSize,
                resize_on_border: l.resizeOnBorder,
                allow_tearing: l.allowTearing,
                layout: l.layout
            },
            decoration: {
                rounding: live ? Theme.panelRadius : 8,
                blur: fxOn ? blur : { enabled: false },
                shadow: live && Theme.themeType === "sekai"
                    ? { enabled: Theme.panelStroke > 0 && Theme.presetShadow > 0,
                        range: 1, sharp: true }
                    : fxOn
                    ? { enabled: true, range: high ? l.shadowRange + 12 : l.shadowRange, render_power: l.shadowPower }
                    : { enabled: false }
            },
            animations: { enabled: !live ? animationsEnabled
                : terminalAnimations ? Theme.themeVariant?.animations === true
                : motionPolicy === "auto" ? animationsEnabled : motionPolicy === "on" }
        }

        // Proportional blur needs the shader blur blend path.
        const blendOn = fxOn && l.blurProportional

        const stmts = []
        stmts.push("hl.config({ render = { expand_undersized_textures = " + (l.expandUndersized ? "true" : "false")
            + (blendOn ? ", use_shader_blur_blend = true" : "") + " } })")
        stmts.push("hl.config(" + luaTable(cfg, 0) + ")")
        stmts.push("hl.curve(\"easeOut\", { type = \"bezier\", points = { {0.05, 0.9}, {0.1, 1.0} } })")
        if (!live) {
            stmts.push(animLine("windows",    l.speedWindows,    "easeOut"))
            stmts.push(animLine("windowsIn",  l.speedWindows,    "genesisMotion", "slide"))
            stmts.push(animLine("windowsOut", l.speedWindows,    "genesisMotion", "slide"))
            stmts.push(animLine("windowsMove", l.speedWindows,   "genesisMotion"))
            stmts.push(animLine("border",     l.speedBorder,     "default"))
            stmts.push(animLine("fade",       l.speedFade,       "default"))
            stmts.push(animLine("workspaces", l.speedWorkspaces, "genesisMotion", l.workspaceStyle))
        }
        const layerBlur = fxOn && l.blurLayers
        stmts.push("hl.layer_rule({ name = \"qs\", match = { namespace = \"^(quickshell|settings|notifications|powermenu|powermenu-settings|mediaosd|mediaosd-settings|recorder-osd|todo|wheel|colorpicker|colorpicker-editor)$\" }, blur = "
        + (layerBlur ? "true" : "false")
        + ", blur_popups = " + (layerBlur ? "true" : "false")
        + ", ignore_alpha = " + round2(effectiveBlurAlpha) + " })")
        stmts.push('hl.layer_rule({ name = "43pr-popup-system-blur", match = { namespace = "^43pr-bar-popups$" }, blur = '
            + (layerBlur ? "true" : "false") + ', ignore_alpha = 0.01 })')
        return stmts
    }

    // Full file text for state/look.lua (pretty-printed, with header).
    // hyprland.lua loads this file at startup / reload so the look survives reboots.
    function lookLua() {
        const s = lookStatements()
        return "-- ---- LOOK AND FEEL ----\n\n" + s[0] + "\n" + s[1] + "\n\n" + s[2] + "\n\n" + s.slice(3).join("\n")
    }

    // One single-line statement per hyprctl call, same pattern as DisplayPage.
    // Never start an argument with "-" (hyprctl would read it as a flag), so no comments here.
    function evalCommand() {
        const cmds = lookStatements(true).map(s =>
            "hyprctl eval '" + s.replace(/\s*\n\s*/g, " ").replace(/'/g, "") + "'")
        return cmds.join("; ")
    }

    // ------------------------------------------------------------------
    // Power profile (D-Bus via PowerProfiles, no processes)
    // ------------------------------------------------------------------

    function setProfile(id) {
        if (id === "power-saver") PowerProfiles.profile = PowerProfile.PowerSaver
        else if (id === "balanced") PowerProfiles.profile = PowerProfile.Balanced
        else if (id === "performance" && PowerProfiles.hasPerformanceProfile)
            PowerProfiles.profile = PowerProfile.Performance
    }

    // Effective animation state depends on power state, so re-apply and re-persist
    // when it flips (e.g. battery drops below the threshold).
    onAnimationsEnabledChanged: {
        applyTimer.restart()
        saveTimer.restart()
    }

    // Background opacity affects the blur threshold cap.
    Connections {
        target: Theme
        function onBgAlphaChanged() {
            applyTimer.restart()
            saveTimer.restart()
        }
    }

    // ------------------------------------------------------------------
    // Apply / persist
    // ------------------------------------------------------------------

    FileView {
        id: settingsFile
        path: page.stateDir + "/performance.json"
        // live reload: a restored profile (or any external edit) updates this page at once
        watchChanges: true
        onFileChanged: reload()
        // Non-blocking: settings are applied from onLoaded / onLoadFailed.
        onLoaded: {
            if (!page.settingsReady) {
                page.loadSettings()
                page.lastSyncedWindowRadius = page.look.rounding
                page.markReady()
            } else if (settingsFile.text() !== page.lastSavedJson) {
                // changed by something other than our own persist(): take it over
                page.lastSavedJson = settingsFile.text()
                page.loadSettings()
                page.syncWindowRadius()
                page.lastLua = ""
                applyTimer.restart()
            }
        }
        // Missing file on first run is normal: start from defaults.
        onLoadFailed: error => page.markReady()
        onSaveFailed: error => page.lastSavedJson = ""
        onSaved: page.syncWindowRadius()
    }

    function syncWindowRadius() {
        if (lastSyncedWindowRadius === look.rounding) return
        lastSyncedWindowRadius = look.rounding
        Quickshell.execDetached(["python3", Quickshell.env("HOME") + "/.config/43pr/bin/theme.py", "app-radius"])
    }

    FileView {
        id: lookFile
        path: page.stateDir + "/look.lua"
        preload: false   // write-only
        onSaveFailed: error => page.lastSavedLua = ""
    }

    // Also needed by Theme.setHub(), which persists to state/hub.json.
    Process {
        id: stateDirProcess
        command: ["mkdir", "-p", page.stateDir]
    }
    Process {
        id: rofiSync
        command: ["python3", Quickshell.env("HOME") + "/.config/43pr/bin/theme.py", "apply"]
    }
    function syncRofiBorder(v) {
        rofiSync.environment = ({ BORDER_OPACITY: String(round2(v)) })
        if (!rofiSync.running) rofiSync.running = true
    }

    Process {
        id: hyprApply
        stdout: StdioCollector {
            onStreamFinished: {
                const t = text.trim()
                if (t.length > 0 && t.split("\n").some(l => l.trim() !== "" && l.trim() !== "ok"))
                    console.log("[look] hyprctl:", t)
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) console.warn("[look] hyprctl error:", text.trim())
        }
    }

    // ---- Background picture: file chooser (zenity or kdialog, whichever is installed) ----
    Process {
        id: pickProc
        command: ["sh", "-c",
            "if command -v zenity >/dev/null 2>&1; then "
            + "zenity --file-selection --title='Choose background picture' "
            + "--file-filter='Images | *.png *.jpg *.jpeg *.webp *.bmp *.gif' 2>/dev/null; "
            + "elif command -v kdialog >/dev/null 2>&1; then "
            + "kdialog --getopenfilename \"$HOME\" 'image/*' 2>/dev/null; "
            + "else echo 'no file chooser found (install zenity or kdialog), or type the path' >&2; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = page.cleanPath(text)
                if (p !== "") {
                    Theme.setHub("bgImagePath", p)
                    Theme.setHub("bgImageEnabled", true)
                }
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim().length > 0) console.warn("[hub] picture chooser:", text.trim())
        }
    }

    function pickImage() {
        if (!pickProc.running) pickProc.running = true
    }

    // Accepts a typed/pasted path: trims whitespace and surrounding quotes,
    // turns file:// URLs into plain paths, expands a leading ~.
    function cleanPath(raw) {
        let p = String(raw).trim().replace(/^["']|["']$/g, "")
        if (p.indexOf("file://") === 0) p = decodeURIComponent(p.substring(7))
        if (p === "~" || p.indexOf("~/") === 0) p = Quickshell.env("HOME") + p.substring(1)
        return p
    }

    function markReady() {
        if (settingsReady) return
        settingsReady = true
        applyTimer.restart()
    }

    function applyLook() {
        if (!settingsReady) return
        if (hyprApply.running) { applyTimer.restart(); return }
        const cmd = evalCommand()
        if (cmd === lastLua) return
        lastLua = cmd
        hyprApply.command = ["sh", "-c", cmd]
        hyprApply.running = true
    }

    function loadSettings() {
        try {
            const saved = JSON.parse(settingsFile.text())
            if (["auto", "on", "off"].indexOf(saved.animations) !== -1) animationMode = saved.animations
            if (["off", "moderate", "high"].indexOf(saved.effects) !== -1) effectsLevel = saved.effects
            if (typeof saved.qsOpacityFollow === "boolean") qsOpacityFollow = saved.qsOpacityFollow

            if (saved.look && typeof saved.look === "object") {
                const n = Object.assign({}, lookDefaults)
                const keys = Object.keys(n)
                for (let i = 0; i < keys.length; i++) {
                    const k = keys[i]
                    if (k === "blurOpts") continue   // validated separately below
                    if (saved.look[k] !== undefined && typeof saved.look[k] === typeof n[k])
                        n[k] = saved.look[k]
                }
                if (["dwindle", "scrolling", "master"].indexOf(n.layout) === -1) n.layout = lookDefaults.layout
                if (["slide", "slidefade", "slidevert", "slidefadevert"].indexOf(n.workspaceStyle) === -1)
                    n.workspaceStyle = lookDefaults.workspaceStyle
                if (blurVariantOptions.indexOf(n.blurVariant) === -1) n.blurVariant = lookDefaults.blurVariant

                // Per-variant options: keep only known keys, clamp numbers, normalize colors.
                const opts = {}
                const savedOpts = (saved.look.blurOpts && typeof saved.look.blurOpts === "object") ? saved.look.blurOpts : {}
                const variants = Object.keys(variantSpecs)
                for (let vi = 0; vi < variants.length; vi++) {
                    const specs = variantSpecs[variants[vi]]
                    for (let si = 0; si < specs.length; si++) {
                        const s = specs[si]
                        const ok = optKey(variants[vi], s.key)
                        const raw = savedOpts[ok]
                        if (raw === undefined) continue
                        if (s.type === "color") {
                            const hex = normalizeHex(raw)
                            if (hex !== "") opts[ok] = hex
                        } else if (typeof raw === "number" && isFinite(raw)) {
                            opts[ok] = Math.max(s.from, Math.min(s.to, raw))
                        }
                    }
                }
                n.blurOpts = opts
                look = n
            }
        } catch (error) {
            console.warn("[look] could not parse performance.json, using defaults:", error)
        }
    }

    function setAnimationMode(mode) {
        animationMode = mode
        saveTimer.restart()
        applyTimer.restart()
    }

    function setEffectsLevel(level) {
        effectsLevel = level
        saveTimer.restart()
        applyTimer.restart()
    }

    function setQsOpacityFollow(v) {
        qsOpacityFollow = v
        saveTimer.restart()
    }

    function setLook(key, value) {
        if (look[key] === value) return
        const n = Object.assign({}, look)
        n[key] = value
        look = n
        saveTimer.restart()
        applyTimer.restart()
    }

    // Sets one option of one blur variant (spec = entry from variantSpecs).
    function setBlurOpt(variant, spec, value) {
        const v = typeof value === "number" ? +value.toFixed(4) : value
        if (optValue(variant, spec) === v) return
        const opts = Object.assign({}, look.blurOpts)
        opts[optKey(variant, spec.key)] = v
        const n = Object.assign({}, look)
        n.blurOpts = opts
        look = n
        saveTimer.restart()
        applyTimer.restart()
    }

    function resetLook() {
        look = Object.assign({}, lookDefaults)
        saveTimer.restart()
        applyTimer.restart()
    }

    // Writes performance.json (UI state) and look.lua (read by Hyprland at boot/reload).
    // Skips writes whose content has not changed.
    function persist() {
        if (!settingsReady) return

        const json = JSON.stringify({
            animations: animationMode,
            effects: effectsLevel,
            qsOpacityFollow: qsOpacityFollow,
            look: look
        }, null, 2)
        if (json !== lastSavedJson) {
            lastSavedJson = json
            settingsFile.setText(json)
        }

        const lua = lookLua() + "\n"
        if (lua !== lastSavedLua) {
            lastSavedLua = lua
            lookFile.setText(lua)
        }
    }

    Timer { id: applyTimer; interval: 250; onTriggered: page.applyLook() }
    Timer { id: saveTimer; interval: 300; onTriggered: page.persist() }

    // ------------------------------------------------------------------
    // Quick jump (section chips at the top of the page)
    // ------------------------------------------------------------------

    NumberAnimation {
        id: jumpAnim
        target: flick
        property: "contentY"
        duration: 220
        easing.type: Easing.OutCubic
    }

    function jumpTo(item) {
        if (!item) return
        jumpAnim.stop()
        jumpAnim.from = flick.contentY
        jumpAnim.to = Math.max(0, Math.min(item.y, flick.contentHeight - flick.height))
        jumpAnim.start()
    }

    // ------------------------------------------------------------------
    // Reusable inline components (same pattern as BarPage)
    //
    // Controls size themselves from their parent: inside a `Cols` grid they
    // take one cell (parent.cellWidth), anywhere else they take the full width.
    // ------------------------------------------------------------------

    component Cols: Grid {
        property int cols: 2
        readonly property real cellWidth: Math.floor((width - (cols - 1) * columnSpacing) / cols)
        width: parent.width
        columns: cols
        columnSpacing: 12
        rowSpacing: 6
    }

    component SectionTitle: Text {
        color: Theme.text
        font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeSection; font.bold: true; font.letterSpacing: 2
    }

    component GroupLabel: Text {
        color: Theme.accent2
        font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeGroup; font.bold: true; font.letterSpacing: 1
    }

    component Note: Text {
        width: parent.width
        wrapMode: Text.WordWrap
        color: Theme.textDim
        font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeSmall
    }

    component Divider: Rectangle {
        width: parent.width; height: 1
        color: Theme.border
        opacity: 0.5
    }

    component Card: Rectangle {
        id: card
        default property alias contentData: cardColumn.data
        width: parent.width
        height: cardColumn.implicitHeight + 20
        radius: Theme.radius
        color: "#00000000"; border.width: 1; border.color: Theme.border

        Column {
            id: cardColumn
            x: 10; y: 10
            width: parent.width - 20
            spacing: 8
        }
    }

    component SmallButton: Rectangle {
        id: sb
        property string label: ""
        property bool current: false
        property bool buttonEnabled: true
        signal clicked()
        height: 26; radius: Theme.panelRadius
        activeFocusOnTab: buttonEnabled && visible
        Keys.onReturnPressed: if (buttonEnabled) clicked()
        Keys.onEnterPressed: if (buttonEnabled) clicked()
        Keys.onSpacePressed: if (buttonEnabled) clicked()
        opacity: buttonEnabled ? 1.0 : 0.35
        color: current ? Theme.alpha(Theme.accent, 0.10) : (sbMouse.containsMouse ? Theme.alpha(Theme.accent, 0.08) : "#00000000")
        border.width: 1
        border.color: current || activeFocus || sbMouse.containsMouse ? Theme.accent : Theme.border

        Text {
            anchors.centerIn: parent
            width: Math.min(implicitWidth, sb.width - 8)
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: sb.label
            color: sb.current ? Theme.accent : Theme.text
            font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody; font.bold: true; font.letterSpacing: 1
        }

        MouseArea {
            id: sbMouse
            anchors.fill: parent; hoverEnabled: true
            enabled: sb.buttonEnabled
            cursorShape: Qt.PointingHandCursor
            onClicked: sb.clicked()
        }
    }

    // Section chip: sized to its text, scrolls the page to `target`.
    component NavChip: SmallButton {
        property Item target: null
        width: Math.ceil(navMetrics.advanceWidth) + 20
        height: 22

        TextMetrics {
            id: navMetrics
            text: label
            font.family: Theme.fontFamily
            font.pixelSize: Theme.textSizeBody
            font.bold: true
            font.letterSpacing: 1
        }

        onClicked: page.jumpTo(target)
    }

    // On/off switch as a single button: filled dot + highlight = on.
    component ToggleRow: Item {
        id: tg
        property string label: ""
        property bool checked: false
        signal toggled(bool v)

        width: parent.cellWidth ?? parent.width
        height: 26
        opacity: enabled ? 1.0 : 0.4

        SmallButton {
            width: tg.width; height: tg.height
            label: (tg.checked ? "● " : "○ ") + tg.label
            current: tg.checked
            buttonEnabled: tg.enabled
            onClicked: tg.toggled(!tg.checked)
        }
    }

    // Label + value on one line, drag track right below.
    //   moved     = live value while dragging (only emitted when the value actually changes)
    //   committed = emitted once on release, with the final value (use to persist)
    component BarSlider: Item {
        id: sl
        property string label: ""
        property real from: 0
        property real to: 1
        property real step: 1
        property real value: 0
        property string unit: ""
        property real displayScale: 1
        property int decimals: 0
        property bool dragging: false
        signal moved(real v)
        signal committed(real v)

        activeFocusOnTab: enabled
        Keys.onPressed: event => {
            let next = value
            switch (event.key) {
            case Qt.Key_Left: case Qt.Key_Down: next -= step; break
            case Qt.Key_Right: case Qt.Key_Up: next += step; break
            case Qt.Key_Home: next = from; break
            case Qt.Key_End: next = to; break
            default: return
            }
            next = +Math.max(from, Math.min(to, next)).toFixed(4)
            moved(next)
            committed(next)
            event.accepted = true
        }

        readonly property real ratio: to > from ? Math.max(0, Math.min(1, (value - from) / (to - from))) : 0

        width: parent.cellWidth ?? parent.width
        height: 34
        opacity: enabled ? 1.0 : 0.4

        Text {
            anchors.left: parent.left; anchors.right: valueText.left; anchors.rightMargin: 6
            y: 0
            elide: Text.ElideRight
            text: sl.label
            color: Theme.textDim
            font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody; font.letterSpacing: 1
        }

        Text {
            id: valueText
            anchors.right: parent.right; y: 0
            text: (sl.value * sl.displayScale).toFixed(sl.decimals) + sl.unit
            color: Theme.accent2
            font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeSmall
        }

        Rectangle {
            id: track
            anchors.left: parent.left; anchors.right: parent.right
            y: 24; height: 4; radius: 2
            color: sl.activeFocus ? Theme.accent2 : Theme.border

            Rectangle {
                width: knob.x + knob.width / 2
                height: parent.height; radius: 2
                color: Theme.accent
            }
            Rectangle {
                id: knob
                width: 12; height: 12; radius: 6
                anchors.verticalCenter: parent.verticalCenter
                x: sl.ratio * (track.width - width)
                color: Theme.accent
            }
        }

        MouseArea {
            anchors.left: parent.left; anchors.right: parent.right
            y: 14; height: 20
            hoverEnabled: true
            preventStealing: true      // keep the page from scrolling while dragging
            enabled: sl.enabled
            cursorShape: Qt.PointingHandCursor

            function apply(mx) {
                const usable = track.width - knob.width
                if (usable <= 0) return
                const r = Math.max(0, Math.min(1, (mx - knob.width / 2) / usable))
                const raw = sl.from + r * (sl.to - sl.from)
                const v = sl.step > 0 ? +(Math.round(raw / sl.step) * sl.step).toFixed(4) : raw
                if (v !== sl.value) sl.moved(v)
            }
            onPressed: m => { sl.dragging = true; apply(m.x) }
            onPositionChanged: m => { if (pressed) apply(m.x) }
            onReleased: { if (sl.dragging) { sl.dragging = false; sl.committed(sl.value) } }
            onCanceled: sl.dragging = false
        }
    }

    // Label on top, one button per option side by side (wraps after `maxCols`).
    component BarChoice: Item {
        id: ch
        property string label: ""
        property var options: []
        property string current: ""
        property int maxCols: 4
        property var labels: ({})          // optional id → display text (default: id in upper case)
        property var disabledOptions: []   // ids shown dimmed and not clickable
        signal picked(string v)

        readonly property int cols: Math.max(1, Math.min(options.length, maxCols))

        width: parent.cellWidth ?? parent.width
        height: lbl.implicitHeight + 3 + flow.implicitHeight
        opacity: enabled ? 1.0 : 0.4

        Text {
            id: lbl
            text: ch.label
            color: Theme.textDim
            font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody; font.letterSpacing: 1
        }

        Flow {
            id: flow
            y: lbl.implicitHeight + 3
            width: parent.width
            spacing: 6

            Repeater {
                model: ch.options
                delegate: SmallButton {
                    required property string modelData
                    width: Math.floor((ch.width - (ch.cols - 1) * 6) / ch.cols)
                    label: ch.labels[modelData] ?? modelData.toUpperCase()
                    current: modelData === ch.current
                    buttonEnabled: ch.enabled && ch.disabledOptions.indexOf(modelData) < 0
                    onClicked: ch.picked(modelData)
                }
            }
        }
    }

    // Label on top; colour swatch + hex text field below.
    // Accepts RRGGBB or RRGGBBAA (with or without # / 0x); emits "#rrggbbaa" when valid.
    component HexInput: Item {
        id: hx
        property string label: ""
        property string value: "#ffffffff"
        signal picked(string v)

        width: parent.cellWidth ?? parent.width
        height: hxLabel.implicitHeight + 3 + 26
        opacity: enabled ? 1.0 : 0.4

        // Keep the field in sync when the value changes from elsewhere (reset, variant switch).
        onValueChanged: hexField.text = hx.value

        Text {
            id: hxLabel
            width: parent.width
            elide: Text.ElideRight
            text: hx.label
            color: Theme.textDim
            font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody; font.letterSpacing: 1
        }

        Row {
            y: hxLabel.implicitHeight + 3
            width: parent.width
            spacing: 6

            Rectangle {
                id: swatch
                width: 26; height: 26; radius: Theme.radius
                color: page.hexToQt(hx.value)
                border.width: 1; border.color: Theme.border
            }

            Rectangle {
                width: parent.width - swatch.width - parent.spacing
                height: 26; radius: Theme.radius
                color: "#00000000"; clip: true
                border.width: 1
                border.color: hexField.activeFocus ? Theme.accent : Theme.border

                TextInput {
                    id: hexField
                    anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true; selectByMouse: true
                    maximumLength: 12
                    enabled: hx.enabled
                    text: hx.value
                    color: Theme.text
                    selectionColor: Theme.accent
                    font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody
                    onEditingFinished: {
                        const n = page.normalizeHex(text)
                        if (n !== "") {
                            hx.picked(n)
                            text = n
                        } else {
                            text = hx.value
                        }
                    }
                }
            }
        }
    }

    // Header row of a section: title on the left, optional action button on the right.
    component SectionHeader: Item {
        id: sh
        property string title: ""
        property string actionLabel: ""
        signal action()
        width: parent.width
        height: 22

        SectionTitle {
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            text: sh.title
        }
        SmallButton {
            visible: sh.actionLabel !== ""
            anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter
            width: 80; height: 22
            label: sh.actionLabel
            onClicked: sh.action()
        }
    }
    // UI
    Flickable {
        id: flick
        anchors.fill: parent 
        anchors.leftMargin: page.marginLeft
        anchors.rightMargin: 0    
        anchors.topMargin: page.marginTop
        anchors.bottomMargin: page.marginBottom
        contentWidth: width
        contentHeight: content.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        
        ScrollBar.vertical: ScrollBar {
            id: scrollBar
            implicitWidth: 8
            leftPadding: 4
            rightPadding: 0
            topPadding: 35
            bottomPadding: 8
            background: Rectangle { color: "transparent" }
            contentItem: Rectangle {
                implicitWidth: 4
                radius: width / 2
                color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0.3)
            }
        }
        Column {
            id: content
            width: flick.width - page.marginRight
            spacing: 8

            // ---------------- TITLE + QUICK JUMP ----------------
            Item {
                width: parent.width; height: 26
                Text {
                    anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
                    text: "APPEARANCE"; color: Theme.text
                    font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeTitle; font.letterSpacing: 3
                }
            }

            Rectangle { width: parent.width; height: 1; color: Theme.border }

            Flow {
                width: parent.width
                spacing: 6
                Repeater {
                    model: [
                        ["Theme", secTheme], ["Interface", secImage],
                        ["Accessibility", interfaceOptions], ["Motion", secAnim], ["Borders", winOptions], ["Effects", secBlur]
                    ]
                    delegate: SmallButton {
                        required property var modelData
                        width: 102
                        label: modelData[0]
                        onClicked: {
                            const offset = modelData[1].mapToItem(content, 0, 0).y
                            flick.contentY = Math.min(offset, Math.max(0, flick.contentHeight - flick.height))
                        }
                    }
                }
            }
            PaletteControls {
                id: secTheme
                width: parent.width
                onTemplatesRequested: page.templatesRequested()
            }
            SectionTitle { text: "DESKTOP STYLE" }
            Card {
                BarChoice {
                    label: "DESKTOP STYLE"
                    options: ["minimal", "sekai", "terminal"]
                    labels: ({minimal: "MINIMAL", sekai: "SEKAI POP", terminal: "TERMINAL"})
                    current: Theme.themeType
                    onPicked: value => Theme.selectThemeType(value)
                }
                BarChoice {
                    visible: Theme.themeType === "terminal"
                    label: "TERMINAL SESSION"
                    options: ["open"]
                    labels: ({open: "OPEN TERMOS DESKTOP"})
                    onPicked: Theme.openTerminalDesktop()
                }
                BarChoice {
                    visible: Theme.themeType === "terminal"
                    label: "TERMINAL ANIMATIONS"
                    options: ["off", "on"]
                    current: Theme.themeVariant?.animations === true ? "on" : "off"
                    onPicked: value => Theme.setMotionOptions({animations: value === "on"})
                }
                BarSlider {
                    visible: Theme.themeType === "terminal"
                    label: "TERMOS TEXT SIZE"
                    from: 9; to: 22; step: 1; unit: " pt"
                    value: Theme.themeVariant?.termosFontSize ?? 15
                    onMoved: v => Theme.changePreset({termosFontSize: v}, false)
                    onCommitted: v => Theme.changePreset({termosFontSize: v}, true)
                }
                BarSlider {
                    label: "WINDOW OPACITY"
                    from: 20
                    to: 100
                    unit: "%"
                    value: Math.round(Theme.windowOpacity * 100)
                    onCommitted: v => Theme.setWindowOpacity(v / 100)
                }
            }

            Card {
                visible: Theme.themeVariant !== null
                Cols {
                    Repeater {
                        model: [
                            ["CORNER RADIUS", "radius", 0, 36, " px"],
                            ["OUTLINE WIDTH", "stroke", 0, 8, " px"],
                            ["BOTTOM & RIGHT EDGE", "shadow", 0, 14, " px"]
                        ]
                        delegate: BarSlider {
                            required property var modelData
                            visible: modelData[1] === "stroke" || Theme.themeType === "sekai"
                            label: modelData[0]
                            from: modelData[2]
                            to: modelData[3]
                            unit: modelData[4]
                            value: Theme.themeVariant?.[modelData[1]] ?? 5
                            onMoved: v => Theme.changePreset({[modelData[1]]: v}, false)
                            onCommitted: v => Theme.changePreset({[modelData[1]]: v}, true)
                        }
                    }
                }
                BarChoice {
                    visible: Theme.themeType === "terminal"
                    label: "TERMINAL ACCENT"
                    options: ["wallpaper", "graphite", "mint", "violet", "amber", "ice"]
                    labels: ({wallpaper: "WALLPAPER", graphite: "GRAPHITE", mint: "MINT", violet: "VIOLET", amber: "AMBER", ice: "ICE"})
                    current: Theme.themeVariant?.accent ?? "wallpaper"
                    onPicked: value => Theme.changePreset({accent: value, customAccent: ""}, true)
                }
                HexInput {
                    visible: Theme.themeType === "terminal"
                    label: "CUSTOM ACCENT"
                    value: (Theme.themeVariant?.customAccent || Theme.accentSolid.toString()) + "ff"
                    onPicked: value => Theme.changePreset({customAccent: value.slice(0, 7)}, true)
                }
                BarChoice {
                    label: "PRESET"
                    options: ["reset"]
                    labels: ({reset: "RESET APPEARANCE"})
                    onPicked: Theme.resetPreset()
                }
            }

            // ---------------- PERFORMANCE ----------------
            Column {
                id: secPerf
                width: parent.width; spacing: 6
                topPadding: 2

                SectionTitle { text: "PERFORMANCE" }

                Card {
                    Cols {
                        BarChoice {
                            label: "ANIMATIONS"
                            options: page.animationOptions
                            current: page.animationMode
                            onPicked: v => page.setAnimationMode(v)
                        }
                        BarChoice {
                            label: "BLUR & SHADOWS"
                            options: page.effectsOptions
                            current: page.effectsLevel
                            onPicked: v => page.setEffectsLevel(v)
                        }
                    }

                    BarChoice {
                        label: "POWER PROFILE"
                        options: page.profileOptions
                        labels: page.profileLabels
                        disabledOptions: page.unavailableProfiles
                        current: page.currentProfile
                        onPicked: v => page.setProfile(v)
                    }
                }
            }

            // ---------------- WINDOWS & GAPS ----------------
            Column {
                id: secWindows
                width: parent.width; spacing: 6
                topPadding: 2

                SectionHeader {
                    title: "WINDOWS & GAPS"
                    actionLabel: "RESET"
                    onAction: page.resetLook()
                }

                Card {
                    GroupLabel { text: "GAPS" }
                    Cols {
                        BarSlider {
                            label: "INNER"
                            from: 0; to: 40; step: 1; unit: " px"
                            value: page.look.gapsIn
                            onMoved: v => page.setLook("gapsIn", v)
                        }
                        BarSlider {
                            label: "OUTER TOP"
                            from: 0; to: 60; step: 1; unit: " px"
                            value: page.look.gapsTop
                            onMoved: v => page.setLook("gapsTop", v)
                        }
                        BarSlider {
                            label: "OUTER RIGHT"
                            from: 0; to: 60; step: 1; unit: " px"
                            value: page.look.gapsRight
                            onMoved: v => page.setLook("gapsRight", v)
                        }
                        BarSlider {
                            label: "OUTER BOTTOM"
                            from: 0; to: 60; step: 1; unit: " px"
                            value: page.look.gapsBottom
                            onMoved: v => page.setLook("gapsBottom", v)
                        }
                        BarSlider {
                            label: "OUTER LEFT"
                            from: 0; to: 60; step: 1; unit: " px"
                            value: page.look.gapsLeft
                            onMoved: v => page.setLook("gapsLeft", v)
                        }
                    }

                    Divider {}

                    GroupLabel { id: winOptions; text: "WINDOWS" }
                    Cols {
                        BarSlider {
                            label: "BORDER SIZE"
                            from: 0; to: 8; step: 1; unit: " px"
                            value: Theme.themeType === "sekai" ? Theme.panelStroke : page.look.borderSize
                            onMoved: v => {
                                if (Theme.themeType === "sekai") Theme.changePreset({stroke: v}, false)
                                else page.setLook("borderSize", v)
                            }
                            onCommitted: v => {
                                if (Theme.themeType === "sekai") Theme.changePreset({stroke: v}, true)
                            }
                        }
                        BarSlider {
                            label: "ACCENT COLOR OPACITY"
                            from: page.borderOpacityMin; to: page.borderOpacityMax; step: 0.05
                            unit: "%"; displayScale: 100
                            value: Theme.borderOpacity
                            onMoved: v => Theme.borderOpacity = v
                            onCommitted: v => { Theme.setHub("borderOpacity", page.round2(v)); page.syncRofiBorder(v) }
                        }
                        BarChoice {
                            label: "BORDER STYLE"
                            enabled: page.look.borderSize > 0
                            options: page.borderStyleOptions
                            current: Theme.hyprBorderStyle
                            onPicked: v => Theme.setHub("hyprBorderStyle", v)
                        }
                    }
                    Note {
                        visible: page.look.borderSize === 0
                        text: "Set BORDER SIZE above 0 to see the border style and accent opacity."
                    }

                    Cols {
                        cols: 3
                        ToggleRow {
                            label: "RESIZE ON BORDER"; checked: page.look.resizeOnBorder
                            onToggled: v => page.setLook("resizeOnBorder", v)
                        }
                        ToggleRow {
                            label: "ALLOW TEARING"; checked: page.look.allowTearing
                            onToggled: v => page.setLook("allowTearing", v)
                        }
                        ToggleRow {
                            label: "EXPAND TEXTURES"; checked: page.look.expandUndersized
                            onToggled: v => page.setLook("expandUndersized", v)
                        }
                    }

                    BarChoice {
                        label: "LAYOUT"
                        options: page.layoutOptions
                        current: page.look.layout
                        onPicked: v => page.setLook("layout", v)
                    }
                }
            }
            // ---------------- ANIMATIONS ----------------
            Column {
                id: secAnim
                width: parent.width; spacing: 6
                topPadding: 2

                SectionTitle {
                    text: page.terminalAnimations ? "TERMINAL MOTION"
                        : Theme.themeType === "sekai" ? "SEKAI POP MOTION" : "MINIMAL MOTION"
                }
                Card {
                    BarChoice {
                        visible: !page.terminalAnimations
                        label: "DESKTOP ANIMATIONS"
                        options: page.animationOptions
                        current: page.motionPolicy
                        onPicked: value => Theme.setMotionOptions({motionPolicy: value})
                    }
                    BarSlider {
                        label: "DEFAULT BOUNCE STRENGTH"
                        from: 0; to: 100; step: 5; unit: "%"
                        value: page.motion.bounceStrength ?? 100
                        onMoved: value => page.motionDraft = ({bounceStrength: value})
                        onCommitted: value => page.saveMotion("bounceStrength", value)
                    }
                    Repeater {
                        model: [
                            ["Window open", "windowsIn", 1.8, "slide bottom", page.windowMotionStyles],
                            ["Window close", "windowsOut", 1.4, "slide bottom", page.windowMotionStyles],
                            ["Window move and resize", "windowsMove", 1.8, "", []],
                            ["Workspace switch", "workspaces", 1.8, "slidefade", page.workspaceMotionStyles],
                            ["Special workspace", "specialWorkspace", 1.8, "slidefade", page.workspaceMotionStyles],
                            ["Panel open", "layersIn", 1.8, "fade", page.layerMotionStyles],
                            ["Panel close", "layersOut", 1.4, "fade", page.layerMotionStyles],
                            ["Window fade in", "fadeIn", 1.8, "", []],
                            ["Window fade out", "fadeOut", 1.4, "", []],
                            ["Focus and opacity fade", "fadeSwitch", 1.8, "", []],
                            ["Popup fade", "fadePopups", 1.8, "", []],
                            ["Border fade", "border", 1.8, "", []]
                        ]
                        delegate: Column {
                            required property var modelData
                            readonly property string easing: page.motion[modelData[1] + "Easing"] ?? "theme"
                            readonly property bool windowTransition: ["windowsIn", "windowsOut"].includes(modelData[1])
                            readonly property bool openingFadeSuppressed: modelData[1] === "fadeIn"
                                && page.motion.windowsInEasing === "bounce" && page.motion.windowsInEnabled !== false
                                && page.motion.windowsInStyle !== "gnomed"
                            readonly property bool coordinatedReflow: modelData[1] === "windowsMove"
                                && ["windowsIn", "windowsOut"].some(leaf => page.motion[leaf + "Easing"] === "bounce"
                                    && page.motion[leaf + "Enabled"] !== false && page.motion[leaf + "Style"] !== "gnomed")
                            readonly property string motionStyle: page.motion[modelData[1] + "Style"] ?? modelData[3]
                            readonly property bool canBounce: !modelData[1].startsWith("fade")
                                && modelData[1] !== "border" && !["fade", "gnomed"].includes(motionStyle)
                            width: parent.width
                            spacing: 6
                            BarChoice {
                                label: modelData[0].toUpperCase()
                                options: ["off", "on"]
                                current: openingFadeSuppressed || page.motion[modelData[1] + "Enabled"] === false ? "off" : "on"
                                enabled: !openingFadeSuppressed
                                onPicked: value => page.saveMotion(modelData[1] + "Enabled", value === "on")
                            }
                            Note {
                                visible: coordinatedReflow
                                text: "Tiles use a shorter, smooth resize while a window bounces in or out."
                            }
                            Note {
                                visible: openingFadeSuppressed
                                text: "Window Open Bounce keeps the window visible throughout the transition."
                            }
                            BarSlider {
                                enabled: !openingFadeSuppressed
                                label: "DURATION"
                                from: 0.5; to: 10; step: 0.1; displayScale: 100; unit: " ms"
                                value: page.motion[modelData[1] + "Speed"]
                                    ?? (modelData[1] === "fadeIn" ? page.motion.windowsInSpeed
                                        : modelData[1] === "fadeOut" ? page.motion.windowsOutSpeed : undefined)
                                    ?? modelData[2]
                                onMoved: value => page.motionDraft = ({[modelData[1] + "Speed"]: value})
                                onCommitted: value => page.saveMotion(modelData[1] + "Speed", value)
                            }
                            BarChoice {
                                visible: modelData[4].length > 0
                                label: "STYLE"
                                options: modelData[4]
                                current: motionStyle
                                onPicked: value => page.saveMotion(modelData[1] + "Style", value)
                            }
                            BarChoice {
                                visible: canBounce
                                enabled: !coordinatedReflow
                                label: windowTransition ? modelData[0].toUpperCase() + " EASING" : "EASING"
                                options: ["theme", "smooth", "bounce"]
                                current: easing
                                onPicked: value => page.saveMotion(modelData[1] + "Easing", value)
                            }
                            BarSlider {
                                visible: canBounce && easing === "bounce" && !coordinatedReflow
                                label: "BOUNCE STRENGTH"
                                from: 0; to: 100; step: 5; unit: "%"
                                value: page.motion[modelData[1] + "BounceStrength"] ?? page.motion.bounceStrength ?? 100
                                onMoved: value => page.motionDraft = ({[modelData[1] + "BounceStrength"]: value})
                                onCommitted: value => page.saveMotion(modelData[1] + "BounceStrength", value)
                            }
                            BarChoice {
                                visible: canBounce && easing === "bounce" && !coordinatedReflow
                                    && page.motion[modelData[1] + "BounceStrength"] !== undefined
                                label: "BOUNCE STRENGTH SOURCE"
                                options: ["default", "custom"]
                                current: "custom"
                                onPicked: value => {
                                    if (value === "default") page.saveMotion(modelData[1] + "BounceStrength", undefined)
                                }
                            }
                        }
                    }
                    BarChoice {
                        visible: page.terminalAnimations
                        label: "MOTION BLUR"
                        options: ["off", "on"]
                        current: page.motion.blur === false ? "off" : "on"
                        onPicked: value => page.saveMotion("blur", value === "on")
                    }
                    Cols {
                        Repeater {
                            model: [
                                ["WORKSPACE SLIDE DISTANCE", "distance", 0, 100,
                                 15, 1, "%"],
                                ["WINDOW POP-IN START SIZE", "size", 0, 100, 70, 1, "%"],
                                ["WINDOW BOUNCE START SIZE", "bounceSize", 0, 85, 60, 1, "%"],
                                ["MOTION BLUR SAMPLES", "samples", 1, 64, 32, 1, ""],
                                ["EASING X1", "x1", 0, 1, 0.22, 0.01, ""],
                                ["EASING Y1", "y1", 0, page.terminalAnimations ? 1 : 1.6, 0.52, 0.01, ""],
                                ["EASING X2", "x2", 0, 1, 0.32, 0.01, ""],
                                ["EASING Y2", "y2", 0, page.terminalAnimations ? 1 : 1.6, 1, 0.01, ""]
                            ]
                            delegate: BarSlider {
                                required property var modelData
                                label: modelData[0]
                                visible: modelData[1] !== "samples" || page.terminalAnimations
                                from: modelData[2]; to: modelData[3]; step: modelData[5]
                                decimals: step < 1 ? 2 : 0
                                unit: modelData[6]
                                value: page.motion[modelData[1]]
                                    ?? (modelData[1] === "distance"
                                        && ["slide", "slidevert"].includes(page.motion.workspacesStyle) ? 100 : modelData[4])
                                onMoved: value => page.motionDraft = ({[modelData[1]]: value})
                                onCommitted: value => page.saveMotion(modelData[1], value)
                            }
                        }
                    }
                    BarChoice {
                        label: "ANIMATION DEFAULTS"
                        options: ["reset"]
                        labels: ({reset: "RESET MOTION"})
                        onPicked: {
                            page.motionDraft = ({})
                            Theme.setMotionOptions({[page.motionKey]: {}, motionPolicy: "auto"})
                        }
                    }
                }

                Card {
                    BarSlider {
                        label: "WAYBAR POPUP FRAME RATE"
                        from: 30; to: 144; step: 1
                        unit: " FPS"
                        value: Theme.shellAnimationFps
                        onMoved: v => Theme.setHub("shellAnimationFps", v)
                    }

                    Note {
                        text: "Applies to the Waybar calendar, Wi-Fi, and Bluetooth popups."
                    }
                }
            }

            // ---------------- HUB ----------------
            Column {
                id: secHub
                width: parent.width; spacing: 6
                topPadding: 2

                SectionHeader {
                    title: "HUB"
                    actionLabel: "RESET"
                    onAction: Theme.resetHub()
                }

                Card {
                    Cols {
                        BarSlider {
                            label: "BACKGROUND OPACITY"
                            from: page.opacityMin; to: page.opacityMax; step: 0.01
                            unit: "%"; displayScale: 100
                            value: Theme.bgAlpha
                            onMoved: v => Theme.bgAlpha = v
                            onCommitted: v => Theme.setHub("bgAlpha", page.round2(v))
                        }
                        BarSlider {
                            label: "TILT STRENGTH"
                            from: page.tiltMin; to: page.tiltMax; step: 0.1; decimals: 1
                            value: Theme.tiltStrength
                            onMoved: v => Theme.tiltStrength = v
                            onCommitted: v => Theme.setHub("tiltStrength", page.round2(v))
                        }
                        BarSlider {
                            label: "WINDOW SCALE"
                            from: page.scaleMin; to: page.scaleMax; step: 0.05
                            unit: "%"; displayScale: 100
                            value: Theme.settingsScale
                            onMoved: v => Theme.settingsScale = page.round2(v)
                            onCommitted: v => Theme.setHub("settingsScale", page.round2(v))
                        }
                    }

                    ToggleRow {
                        id: interfaceOptions
                        label: "SYNC OPACITY"; checked: page.qsOpacityFollow
                        onToggled: v => page.setQsOpacityFollow(v)
                    }
                }
            }

            // ---------------- BACKGROUND IMAGE ----------------
            Column {
                id: secImage
                width: parent.width; spacing: 6
                topPadding: 2
                bottomPadding: 6

                SectionTitle { text: "BACKGROUND IMAGE" }

                Note {
                    visible: Theme.bgAlpha > 0.9
                    text: "Lower BACKGROUND OPACITY in HUB to see the picture."
                }

                Card {
                    Row {
                        width: parent.width; spacing: 6

                        SmallButton {
                            id: useBtn
                            width: 110
                            label: (Theme.bgImageEnabled ? "● " : "○ ") + "USE PICTURE"
                            current: Theme.bgImageEnabled
                            onClicked: Theme.setHub("bgImageEnabled", !Theme.bgImageEnabled)
                        }

                        Rectangle {
                            width: parent.width - parent.spacing * 2 - useBtn.width - browseBtn.width
                            height: 26; radius: Theme.radius
                            color: "#00000000"; clip: true
                            border.width: 1
                            border.color: pathInput.activeFocus ? Theme.accent : Theme.border

                            TextInput {
                                id: pathInput
                                anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
                                verticalAlignment: TextInput.AlignVCenter
                                clip: true; selectByMouse: true
                                text: Theme.bgImagePath
                                color: Theme.text
                                selectionColor: Theme.accent
                                font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody
                                onEditingFinished: Theme.setHub("bgImagePath", page.cleanPath(text))
                            }

                            Text {
                                anchors.fill: parent; anchors.leftMargin: 8
                                verticalAlignment: Text.AlignVCenter
                                visible: pathInput.text === "" && !pathInput.activeFocus
                                text: "/path/to/picture.jpg"
                                color: Theme.textFaint
                                font.family: Theme.fontFamily; font.pixelSize: Theme.textSizeBody
                            }
                        }

                        SmallButton {
                            id: browseBtn
                            width: 80
                            label: "BROWSE"
                            onClicked: page.pickImage()
                        }
                    }

                    Cols {
                        enabled: Theme.bgImageEnabled

                        BarSlider {
                            label: "IMAGE OPACITY"
                            from: 0; to: 1; step: 0.01; unit: "%"; displayScale: 100
                            value: Theme.bgImageOpacity
                            onMoved: v => Theme.bgImageOpacity = v
                            onCommitted: v => Theme.setHub("bgImageOpacity", page.round2(v))
                        }
                        BarSlider {
                            label: "IMAGE BLUR"
                            from: 0; to: 1; step: 0.01; unit: "%"; displayScale: 100
                            value: Theme.bgImageBlur
                            onMoved: v => Theme.bgImageBlur = v
                            onCommitted: v => Theme.setHub("bgImageBlur", page.round2(v))
                        }
                        BarSlider {
                            label: "FADE: TOP OPACITY"
                            from: 0; to: 1; step: 0.01; unit: "%"; displayScale: 100
                            value: Theme.bgImageFadeTop
                            onMoved: v => Theme.bgImageFadeTop = v
                            onCommitted: v => Theme.setHub("bgImageFadeTop", page.round2(v))
                        }
                        BarSlider {
                            label: "FADE: BOTTOM OPACITY"
                            from: 0; to: 1; step: 0.01; unit: "%"; displayScale: 100
                            value: Theme.bgImageFadeBottom
                            onMoved: v => Theme.bgImageFadeBottom = v
                            onCommitted: v => Theme.setHub("bgImageFadeBottom", page.round2(v))
                        }
                    }
                }
            }
            // ---------------- BLUR & SHADOWS ----------------
            Column {
                id: secBlur
                width: parent.width; spacing: 6
                topPadding: 2

                SectionTitle { text: "BLUR & SHADOWS" }

                Note {
                    visible: page.effectsLevel === "off"
                    text: "Blur and shadows are switched off in PERFORMANCE; these options apply once they are on."
                }

                Card {
                    Cols {
                        enabled: page.effectsLevel !== "off"

                        BarSlider {
                            label: "BLUR SIZE"
                            from: 1; to: 20; step: 1
                            value: page.look.blurSize
                            onMoved: v => page.setLook("blurSize", v)
                        }
                        BarSlider {
                            label: "BLUR PASSES"
                            from: 1; to: 6; step: 1
                            value: page.look.blurPasses
                            onMoved: v => page.setLook("blurPasses", v)
                        }
                        BarSlider {
                            label: "VIBRANCY"
                            from: 0; to: 1; step: 0.05; decimals: 2
                            value: page.look.blurVibrancy
                            onMoved: v => page.setLook("blurVibrancy", v)
                        }
                        BarSlider {
                            label: "VIBRANCY DARKNESS"
                            from: 0; to: 1; step: 0.05; decimals: 2
                            value: page.look.blurVibrancyDarkness
                            onMoved: v => page.setLook("blurVibrancyDarkness", v)
                        }
                        BarSlider {
                            label: "NOISE"
                            from: 0; to: 1; step: 0.005; decimals: 3
                            value: page.look.blurNoise
                            onMoved: v => page.setLook("blurNoise", v)
                        }
                        BarSlider {
                            label: "CONTRAST"
                            from: 0; to: 2; step: 0.01; decimals: 2
                            value: page.look.blurContrast
                            onMoved: v => page.setLook("blurContrast", v)
                        }
                        BarSlider {
                            label: "BRIGHTNESS"
                            from: 0; to: 2; step: 0.01; decimals: 2
                            value: page.look.blurBrightness
                            onMoved: v => page.setLook("blurBrightness", v)
                        }
                        BarSlider {
                            label: "SHADOW RANGE"
                            from: 0; to: 50; step: 1
                            value: page.look.shadowRange
                            onMoved: v => page.setLook("shadowRange", v)
                        }
                        BarSlider {
                            label: "SHADOW POWER"
                            from: 1; to: 4; step: 1
                            value: page.look.shadowPower
                            onMoved: v => page.setLook("shadowPower", v)
                        }
                    }

                    Cols {
                        enabled: page.effectsLevel !== "off"

                        ToggleRow {
                            label: "IGNORE OPACITY"; checked: page.look.blurIgnoreOpacity
                            onToggled: v => page.setLook("blurIgnoreOpacity", v)
                        }
                        ToggleRow {
                            label: "NEW OPTIMIZATIONS"; checked: page.look.blurNewOptimizations
                            onToggled: v => page.setLook("blurNewOptimizations", v)
                        }
                        ToggleRow {
                            label: "SPECIAL WORKSPACE"; checked: page.look.blurSpecial
                            onToggled: v => page.setLook("blurSpecial", v)
                        }
                        ToggleRow {
                            label: "BLUR POPUPS"; checked: page.look.blurPopups
                            onToggled: v => page.setLook("blurPopups", v)
                        }
                    }

                    Divider {}

                    // ---- Blur variant (Hyprland 0.57+) ----
                    GroupLabel { text: "BLUR STYLE" }

                    BarChoice {
                        enabled: page.effectsLevel !== "off"
                        label: "VARIANT"
                        options: page.blurVariantOptions
                        labels: page.blurVariantLabels
                        maxCols: 4
                        current: page.look.blurVariant
                        onPicked: v => page.setLook("blurVariant", v)
                    }

                    Note {
                        text: (page.variantNotes[page.look.blurVariant] ?? "")
                            + (page.look.blurVariant !== "kawase"
                                ? " Non-default styles can significantly increase GPU and CPU usage, animated ones the most."
                                : "")
                    }

                    Cols {
                        enabled: page.effectsLevel !== "off"

                        ToggleRow {
                            label: "PROPORTIONAL BLUR"; checked: page.look.blurProportional
                            onToggled: v => page.setLook("blurProportional", v)
                        }
                    }
                    Note {
                        visible: page.look.blurProportional
                        text: "Blur strength follows each pixel's opacity (render:use_shader_blur_blend is enabled for you). It can weaken blur on low-opacity panels, so check PANEL BLUR THRESHOLD below."
                    }

                    // Sliders for the selected variant
                    Cols {
                        visible: page.sliderSpecs.length > 0
                        enabled: page.effectsLevel !== "off"

                        Repeater {
                            model: page.sliderSpecs
                            delegate: BarSlider {
                                required property var modelData
                                label: modelData.label
                                from: modelData.from; to: modelData.to; step: modelData.step
                                decimals: modelData.dec; unit: modelData.unit
                                value: page.optValue(page.look.blurVariant, modelData)
                                onMoved: v => page.setBlurOpt(page.look.blurVariant, modelData, v)
                            }
                        }
                    }

                    // Colour options for the selected variant (hex text input)
                    Cols {
                        visible: page.colorSpecs.length > 0
                        enabled: page.effectsLevel !== "off"

                        Repeater {
                            model: page.colorSpecs
                            delegate: HexInput {
                                required property var modelData
                                label: modelData.label
                                value: page.optValue(page.look.blurVariant, modelData)
                                onPicked: v => page.setBlurOpt(page.look.blurVariant, modelData, v)
                            }
                        }
                    }

                    Divider {}

                    Cols {
                        enabled: page.effectsLevel !== "off"

                        ToggleRow {
                            label: "BLUR PANELS"; checked: page.look.blurLayers
                            onToggled: v => page.setLook("blurLayers", v)
                        }
                        BarSlider {
                            label: "PANEL BLUR THRESHOLD"
                            enabled: page.look.blurLayers
                            from: 0; to: page.blurAlphaCap; step: 0.05; decimals: 2
                            value: page.effectiveBlurAlpha
                            onMoved: v => page.setLook("blurLayerAlpha", v)
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: stateDirProcess.running = true
}
