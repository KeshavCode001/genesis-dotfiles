(() => {
    const id = "43pr-wallpaper-colors";
    let appliedPalette;
    let appliedUserCss;
    let refreshing = false;

    async function readStylesheet(name) {
        const response = await fetch(`/${name}?43pr=${Date.now()}`, { cache: "no-store" });
        if (!response.ok) return;
        return [response.url, await response.text()];
    }

    async function updateColors() {
        const result = await readStylesheet("colors.css");
        if (!result || result[1] === appliedPalette) return;
        const css = result[1];
        const variables = [...css.matchAll(/(--spice-[\w-]+):\s*([^;{}]+);/g)];
        if (!variables.length) return;
        let style = document.getElementById(id);
        if (!style) {
            style = document.createElement("style");
            style.id = id;
            document.head.append(style);
        }
        style.textContent = "html:root, html:root body {" + variables.map(([, name, value]) =>
            `${name}: ${value.trim()} !important;`).join("\n") + "}";
        appliedPalette = css;
    }

    async function updateUserCss() {
        const link = document.querySelector('link.userCSS[href^="user.css"], link.userCSS[href*="/user.css"]');
        if (!link) return;
        const result = await readStylesheet("user.css");
        if (!result || result[1] === appliedUserCss) return;
        link.href = result[0];
        appliedUserCss = result[1];
    }

    async function refreshPalette() {
        if (refreshing || document.hidden) return;
        refreshing = true;
        await Promise.allSettled([updateColors(), updateUserCss()]);
        refreshing = false;
    }

    window.addEventListener("43pr-spotify-palette", refreshPalette);
    document.addEventListener("visibilitychange", refreshPalette);
    setInterval(refreshPalette, 5000);
    refreshPalette();

    const cacheKey = "43pr:marketplace-theme-cache";
    const fallbackId = "43pr-marketplace-theme";
    const nativeStyle = "style.marketplaceUserCSS";

    async function marketplaceSettings() {
        if (!(await indexedDB.databases()).some(db => db.name === "spicetify-marketplace"))
            return undefined;
        const db = await new Promise((resolve, reject) => {
            const request = indexedDB.open("spicetify-marketplace");
            request.onsuccess = () => resolve(request.result);
            request.onerror = () => reject(request.error);
        });
        try {
            const store = db.transaction("settings").objectStore("settings");
            return await new Promise((resolve, reject) => {
                const request = store.getAll();
                request.onsuccess = () => resolve(new Map(request.result.map(({ key, value }) => [key, value])));
                request.onerror = () => reject(request.error);
            });
        } finally {
            db.close();
        }
    }

    async function syncMarketplaceTheme() {
        try {
            const settings = await marketplaceSettings();
            if (!settings) return;
            const selected = settings.get("marketplace:theme-installed");
            const fallback = document.getElementById(fallbackId);
            const native = document.querySelector(nativeStyle);
            if (!selected || native || fallback?.dataset.theme !== selected) fallback?.remove();
            if (!selected) {
                localStorage.removeItem(cacheKey);
            } else if (native?.textContent) {
                localStorage.setItem(cacheKey, JSON.stringify({ selected, css: native.textContent }));
            } else if (!fallback?.isConnected) {
                const cached = JSON.parse(localStorage.getItem(cacheKey) ?? "null");
                if (cached?.selected !== selected || !cached.css) return;
                const style = document.createElement("style");
                style.id = fallbackId;
                style.dataset.theme = selected;
                style.textContent = cached.css;
                document.head.append(style);
            }
        } catch {
            // Marketplace can still load its theme if storage is unavailable.
        }
    }

    let pending;
    const observer = new MutationObserver(records => {
        if (!records.some(record => [...record.addedNodes, ...record.removedNodes]
            .some(node => node instanceof Element && node.matches(nativeStyle)))) return;
        clearTimeout(pending);
        pending = setTimeout(syncMarketplaceTheme, 500);
    });
    observer.observe(document.documentElement, { subtree: true, childList: true });
    syncMarketplaceTheme();

    function savedItems(settings, kind) {
        return JSON.parse(settings.get("marketplace:installed-" + kind) ?? "[]")
            .map(key => JSON.parse(settings.get(key) ?? "null")).filter(Boolean);
    }

    async function restoreMarketplaceAddons() {
        if (!window.Spicetify?.Platform || !window.Spicetify?.React) {
            setTimeout(restoreMarketplaceAddons, 500);
            return;
        }
        try {
            const settings = await marketplaceSettings();
            if (!settings) return;
            const nativeSnippets = document.querySelector("style.marketplaceSnippets");
            const snippets = savedItems(settings, "snippets").map(item => item.code).filter(Boolean);
            if (snippets.length && !nativeSnippets?.textContent.trim()) {
                const style = document.createElement("style");
                style.className = "marketplaceSnippets";
                style.textContent = snippets.join("\n");
                nativeSnippets?.remove();
                document.body.append(style);
            }
            for (const item of savedItems(settings, "extensions")) {
                if (!item.extensionURL) continue;
                const url = new URL(item.extensionURL);
                if (url.protocol !== "https:") continue;
                const filename = url.pathname.split("/").at(-1);
                if ([...document.scripts].some(script => script.src &&
                    new URL(script.src).pathname.split("/").at(-1) === filename)) continue;
                const script = document.createElement("script");
                script.src = url.href;
                if (url.hostname === "raw.githubusercontent.com" && item.user && item.repo && item.branch) {
                    const prefix = `/${item.user}/${item.repo}/${item.branch}/`;
                    if (url.pathname.startsWith(prefix)) {
                        script.src = `https://cdn.jsdelivr.net/gh/${item.user}/${item.repo}@${item.branch}/`
                            + url.pathname.slice(prefix.length);
                    }
                }
                if (url.pathname.endsWith(".mjs")) script.type = "module";
                document.body.append(script);
            }
        } catch (error) {
            console.warn("43PR could not restore Marketplace add-ons", error);
        }
    }

    setTimeout(restoreMarketplaceAddons, 3500);
})();
