let pending = false;

async function refresh() {
    if (pending) return;
    pending = true;
    try {
        const palette = await chrome.runtime.sendMessage("matugen-palette");
        document.documentElement.toggleAttribute("data-genesis-terminal", palette?.mode === "terminal");
    } catch {
        document.documentElement.removeAttribute("data-genesis-terminal");
    } finally {
        pending = false;
    }
}

document.addEventListener("visibilitychange", refresh);
window.addEventListener("focus", refresh);
window.setInterval(() => { if (!document.hidden) refresh(); }, 1000);
refresh();
