// Read lyrics through the already running Spotify client's local integration.
const [title, artist] = process.argv.slice(2);

async function spotifyLyrics(title, artist) {
    const item = window.Spicetify?.Player?.data?.item;
    if (!item?.uri?.startsWith("spotify:track:"))
        return { message: "Spotify has no active track." };

    const normalize = value => (value ?? "").trim().toLowerCase();
    const currentArtist = item.artists?.map(entry => entry.name) ?? [];
    if (normalize(item.name) !== normalize(title)
        || (artist && currentArtist.length && !currentArtist.some(name => normalize(artist).includes(normalize(name)))))
        return { message: "Spotify is playing a different track." };

    let unsynced = [];
    const spicy = window.SpicyLyrics?.db?.objectStores?.lyricsStore?.manager;
    if (spicy?.getRaw) {
        try {
            const raw = await spicy.getRaw(item.uri);
            if (raw) {
                const xml = new DOMParser().parseFromString(raw, "application/xml");
                const milliseconds = value => {
                    if (!value) return null;
                    if (value.endsWith("ms")) return Number.parseFloat(value);
                    const seconds = value.replace(/s$/, "").split(":")
                        .reduce((total, part) => total * 60 + Number(part), 0);
                    return Number.isFinite(seconds) ? seconds * 1000 : null;
                };
                const lines = Array.from(xml.getElementsByTagNameNS("*", "p"), line => ({
                    text: line.textContent.trim(),
                    start: milliseconds(line.getAttribute("begin")),
                    end: milliseconds(line.getAttribute("end")),
                    words: Array.from(line.querySelectorAll("span[begin]"))
                        .filter(span => !span.querySelector("span[begin]")).map(word => ({
                        text: word.textContent,
                        start: milliseconds(word.getAttribute("begin")),
                        end: milliseconds(word.getAttribute("end"))
                    }))
                })).filter(line => line.text);
                const timed = lines.filter(line => Number.isFinite(line.start));
                if (timed.length) return { lines: timed.sort((a, b) => a.start - b.start) };
                unsynced = lines;
            }
        } catch {
            // Spotify can still provide lyrics if the local Spicy entry is unavailable.
        }
    }

    try {
        const track = item.uri.split(":")[2];
        const response = await window.Spicetify.CosmosAsync.get(
            "https://spclient.wg.spotify.com/color-lyrics/v2/track/" + track
            + "?format=json&vocalRemoval=false&market=from_token");
        const synced = response?.lyrics?.syncType === "LINE_SYNCED";
        const lines = response?.lyrics?.lines?.map(line => ({
            text: line.words,
            start: synced ? Number(line.startTimeMs) : null
        }));
        if (synced && lines?.some(line => Number.isFinite(line.start)))
            return { lines: lines.filter(line => Number.isFinite(line.start)).sort((a, b) => a.start - b.start) };
        if (unsynced.length || lines?.length)
            return { lines: unsynced.length ? unsynced : lines, message: "No timed lyrics for this track." };
        return { message: "Spotify has no lyrics for this track." };
    } catch {
        return { lines: unsynced, message: "Spotify couldn’t load timed lyrics for this track." };
    }
}

async function readClient() {
    const pages = await (await fetch("http://127.0.0.1:9333/json/list",
        { signal: AbortSignal.timeout(1000) })).json();
    const page = pages.find(entry => entry.type === "page"
        && entry.url.startsWith("https://xpui.app.spotify.com/"));
    if (!page) return { message: "Spotify’s local lyrics connection is unavailable." };

    const endpoint = new URL(page.webSocketDebuggerUrl);
    if (endpoint.hostname !== "127.0.0.1" || endpoint.port !== "9333")
        throw new Error("Unexpected Spotify endpoint");

    const socket = new WebSocket(endpoint);
    try {
        return await new Promise((resolve, reject) => {
            const timer = setTimeout(() => reject(new Error("Spotify took too long")), 6500);
            socket.addEventListener("open", () => socket.send(JSON.stringify({
                id: 1,
                method: "Runtime.evaluate",
                params: {
                    expression: `(${spotifyLyrics})(${JSON.stringify(title)}, ${JSON.stringify(artist)})`,
                    awaitPromise: true,
                    returnByValue: true
                }
            })));
            socket.addEventListener("message", ({ data }) => {
                const reply = JSON.parse(data);
                if (reply.id !== 1) return;
                clearTimeout(timer);
                resolve(reply.result?.result?.value ?? { message: "Spotify couldn’t read the lyrics." });
            });
            socket.addEventListener("error", () => {
                clearTimeout(timer);
                reject(new Error("Spotify connection failed"));
            });
        });
    } finally {
        socket.close();
    }
}

try {
    console.log(JSON.stringify(await readClient()));
} catch {
    console.log(JSON.stringify({ message: "Open Spotify through its Genesis launcher to load lyrics." }));
}
