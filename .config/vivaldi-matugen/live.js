// Runs only in Vivaldi's own window document.
(() => {
    const endpoint = "chrome://vivaldi-data/css-mods/css";
    const stylesheet = document.querySelector('link[href="' + endpoint + '"]');
    if (!stylesheet) return;

    let previous;
    let pending = false;
    async function refresh() {
        if (pending || document.hidden) return;
        pending = true;
        try {
            const response = await fetch("http://127.0.0.1:41973/palette.css", { cache: "no-cache", signal: AbortSignal.timeout(2000) });
            if (!response.ok) return;
            const css = await response.text();
            if (!css.trim() || css === previous) return;
            const style = document.getElementById("genesis-live-css") ?? document.createElement("style");
            style.id = "genesis-live-css";
            style.textContent = css;
            if (!style.isConnected) stylesheet.after(style);
            previous = css;
        } catch {
            // Keep the last loaded stylesheet if the internal endpoint is unavailable.
        } finally {
            pending = false;
        }
    }

    document.addEventListener("visibilitychange", refresh);
    window.setInterval(refresh, 2500);
    refresh();
})();
