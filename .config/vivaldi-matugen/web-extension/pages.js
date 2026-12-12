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
        const monochrome = palette.monochrome === true;
        if (!enabled && !monochrome) {
            if (applied) DarkReader.disable();
            applied = undefined;
            return;
        }
        const key = [palette.background, palette.text, monochrome].join(":");
        if (key === applied) return;
        // Rebuild the page's generated styles, including the base stylesheet.
        if (applied) {
            DarkReader.disable();
            applied = undefined;
        }
        DarkReader.enable({
            darkSchemeBackgroundColor: monochrome ? "#101010" : palette.background,
            darkSchemeTextColor: monochrome ? "#eeeeee" : palette.text,
            grayscale: monochrome ? 100 : 0,
            selectionColor: monochrome ? "#606060" : "auto"
        }, monochrome ? {ignoreImageAnalysis: ["*"]} : documentFixes(palette));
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
