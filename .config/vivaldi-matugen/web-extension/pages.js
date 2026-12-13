let enabled = false;
let applied;
let pending = false;

// Gmail's cross-origin icon CDN does not allow browser CORS reads.
// Keep those assets intact while recoloring the surrounding interface.
const defaultFixes = location.hostname === "mail.google.com"
    ? {ignoreImageAnalysis: ["*"]}
    : null;
DarkReader.setFetchMethod(url => fetch(url, {mode: "cors", credentials: "same-origin"}));

function documentFixes(palette) {
    if (location.hostname !== "docs.google.com" || !location.pathname.startsWith("/document/"))
        return defaultFixes;

    // Translate white paper to Matugen's background and black ink to its text color.
    const channels = hex => hex.slice(1).match(/../g).map(value => parseInt(value, 16) / 255);
    const paper = channels(palette.background);
    const ink = channels(palette.text);
    const matrix = ink.map((value, channel) => {
        const row = [0, 0, 0, 0, value];
        row[channel] = paper[channel] - value;
        return row.join(" ");
    }).concat("0 0 0 1 0").join(" ");
    const filter = encodeURIComponent(
        `<svg xmlns="http://www.w3.org/2000/svg"><filter id="paper" color-interpolation-filters="sRGB"><feColorMatrix values="${matrix}"/></filter></svg>`
    );
    return {
        css: `@media screen {
            #docs-editor canvas {
                filter: url("data:image/svg+xml,${filter}#paper") !important;
            }
        }`
    };
}

async function refresh() {
    if (pending) return;
    pending = true;
    try {
        const palette = await requestMatugenPalette("matugen-palette");
        if (!palette) return;
        if (!enabled) {
            if (applied) DarkReader.disable();
            applied = undefined;
            return;
        }
        const terminal = palette.mode === "terminal";
        const key = [palette.mode, palette.background, palette.text].join(":");
        if (key === applied) return;
        // Rebuild the page's generated styles, including the base stylesheet.
        if (applied) {
            DarkReader.disable();
            applied = undefined;
        }
        // A single engine owns the page so two extensions cannot race to remove its CSS.
        if (terminal) {
            DarkReader.enable({
                darkSchemeBackgroundColor: "#101010",
                darkSchemeTextColor: "#eeeeee",
                selectionColor: "#606060",
                grayscale: 100,
            }, {ignoreImageAnalysis: ["*"]});
        } else {
            DarkReader.enable({
                darkSchemeBackgroundColor: palette.background,
                darkSchemeTextColor: palette.text,
            }, documentFixes(palette));
        }
        applied = key;
    } catch {
        // Keep the current colors while the local palette is unavailable.
    } finally {
        pending = false;
    }
}

function configure({allSites = true, overrides = {}}) {
    enabled = overrides[location.hostname] ?? allSites;
    refresh();
}

chrome.storage.local.get(["allSites", "overrides"]).then(configure);
chrome.storage.onChanged.addListener((changes, area) => {
    if (area === "local" && ("allSites" in changes || "overrides" in changes))
        chrome.storage.local.get(["allSites", "overrides"]).then(configure);
});
document.addEventListener("visibilitychange", refresh);
window.setInterval(refresh, 2500);
