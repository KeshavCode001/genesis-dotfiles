async function refresh() {
    try {
        const palette = await chrome.runtime.sendMessage("matugen-palette");
        if (!palette) return;
        const root = document.documentElement;
        const active = palette.mode === "sekai";
        root.toggleAttribute("data-genesis-sekai", active);
        if (active && palette.accent) root.style.setProperty("--genesis-sekai-accent", palette.accent);
        else root.style.removeProperty("--genesis-sekai-accent");
    } catch {
        // The browser may invalidate this tab's content script during an extension reload.
    }
}

document.addEventListener("visibilitychange", refresh);
window.addEventListener("focus", refresh);
window.setInterval(() => { if (!document.hidden) refresh(); }, 1000);
refresh();
