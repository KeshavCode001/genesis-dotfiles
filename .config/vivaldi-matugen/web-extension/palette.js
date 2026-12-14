const endpoint = "http://127.0.0.1:41973/palette.css";
let palette;
let lastRead = 0;
let pending;

async function readPalette() {
    if (pending) return pending;
    if (Date.now() - lastRead < 750) return palette;

    pending = (async () => {
        lastRead = Date.now();
        const response = await fetch(endpoint, {
            cache: "no-store",
            signal: AbortSignal.timeout(1800)
        });
        if (response.ok) {
            const css = await response.text();
            const background = css.match(/--colorBg:\s*(#[0-9a-f]{6})\b/i)?.[1];
            const text = css.match(/--colorFg:\s*(#[0-9a-f]{6})\b/i)?.[1];
            const mode = css.match(/--genesis-desktop-mode:\s*(terminal|sekai|minimal)\b/)?.[1] ?? "minimal";
            const accent = css.match(/--colorAccentBg:\s*(#[0-9a-f]{6})\b/i)?.[1];
            const font = css.match(/--genesis-font-family:\s*"([\w ]+)"/)?.[1];
            const fontWeight = Number(css.match(/--genesis-font-weight:\s*(400|700)\b/)?.[1]);
            if (background && text) palette = {background, text, mode, accent, font, fontWeight};
        }
        return palette;
    })().catch(() => palette).finally(() => { pending = undefined; });
    return pending;
}

chrome.runtime.onMessage.addListener((message, sender, respond) => {
    if (message !== "matugen-palette" || sender.id !== chrome.runtime.id) return;
    readPalette().then(result => respond(result ?? null));
    return true;
});
