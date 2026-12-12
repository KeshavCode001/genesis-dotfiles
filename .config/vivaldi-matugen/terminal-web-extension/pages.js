let active = false;
DarkReader.setFetchMethod(url => fetch(url, {mode: "cors", credentials: "same-origin"}));

async function refresh() {
    try {
        const palette = await requestMatugenPalette("matugen-palette");
        if (!palette) return;
        const next = palette.mode === "terminal";
        if (next === active) return;
        if (next) {
            DarkReader.enable({
                darkSchemeBackgroundColor: "#101010",
                darkSchemeTextColor: "#eeeeee",
                selectionColor: "#606060",
                grayscale: 100,
            }, {ignoreImageAnalysis: ["*"]});
        } else {
            DarkReader.disable();
        }
        active = next;
        document.documentElement.toggleAttribute("data-genesis-terminal", active);
    } catch {
        // The browser may invalidate this tab's content script during an extension reload.
    }
}

document.addEventListener("visibilitychange", refresh);
window.setInterval(refresh, 2500);
refresh();
