let enabled = false;
let applied;
let pending = false;
let fontSheet;
let fontKey;

const isDocsEditor = location.hostname === "docs.google.com"
    && location.pathname.startsWith("/document/");

function setWebsiteFont(palette) {
    // Docs measures its title overlay and editor text using its own fonts.
    const family = isDocsEditor ? undefined : palette?.font;
    const bold = palette?.fontWeight === 700;
    const key = family ? family + ":" + bold : "";
    if (key === fontKey) return;
    if (!family) {
        if (fontSheet)
            document.adoptedStyleSheets = document.adoptedStyleSheets.filter(sheet => sheet !== fontSheet);
        fontSheet = undefined;
    } else {
        if (!fontSheet) {
            fontSheet = new CSSStyleSheet();
            document.adoptedStyleSheets = [...document.adoptedStyleSheets, fontSheet];
        }
        fontSheet.replaceSync(`:is(html, body, div, span, h1, h2, h3, h4, h5, h6, p, label, button, input, select, textarea, code, pre, kbd, samp, li, dt, dd, blockquote, td, th, summary, a, [role="heading"], [role="button"], [role="textbox"]):not(:is([data-icon], [data-icon] *, [class*="icon" i], [class*="symbol" i], [class*="glyph" i], [aria-hidden="true"], [contenteditable="true"], [contenteditable="true"] *)) {
            font-family: ${JSON.stringify(family)}, sans-serif !important;
            ${bold ? "font-weight: 700 !important;" : ""}
        }`);
    }
    fontKey = key;
}


// Gmail's cross-origin icon CDN does not allow browser CORS reads.
// Keep those assets intact while recoloring the surrounding interface.
const defaultFixes = location.hostname === "mail.google.com"
    ? {ignoreImageAnalysis: ["*"]}
    : null;
DarkReader.setFetchMethod(url => fetch(url, {mode: "cors", credentials: "same-origin"}));

function documentFixes(palette, terminal) {
    if (!isDocsEditor)
        return terminal ? {ignoreImageAnalysis: ["*"]} : defaultFixes;

    let paperFilter = "grayscale(1) invert(1) contrast(.87)";
    if (!terminal) {
        // Map the canvas's paper and ink to the active palette.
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
        paperFilter = `url("data:image/svg+xml,${filter}#paper")`;
    }
    return {
        ...(terminal ? {ignoreImageAnalysis: ["*"]} : {}),
        css: `@media screen {
            #docs-editor canvas {
                filter: ${paperFilter} !important;
            }
            .docs-title-input-label:not([style*="pointer-events: auto"]) > #docs-title-input-label-inner {
                visibility: hidden !important;
            }
        }`,
    };
}

async function refresh() {
    if (pending) return;
    pending = true;
    try {
        const palette = await requestMatugenPalette("matugen-palette");
        if (!palette) return;
        setWebsiteFont(enabled ? palette : null);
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
            }, documentFixes(palette, terminal));
        } else {
            DarkReader.enable({
                darkSchemeBackgroundColor: palette.background,
                darkSchemeTextColor: palette.text,
            }, documentFixes(palette, terminal));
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
window.addEventListener("focus", refresh);
window.setInterval(() => { if (!document.hidden) refresh(); }, 1000);
