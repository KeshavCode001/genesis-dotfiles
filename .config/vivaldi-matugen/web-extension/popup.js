(async () => {
    const global = document.querySelector("#global");
    const site = document.querySelector("#site");
    const [tab] = await chrome.tabs.query({active: true, currentWindow: true});
    const url = tab?.url && new URL(tab.url);
    const host = url && ["http:", "https:"].includes(url.protocol) ? url.hostname : "";
    let {allSites = true, overrides = {}} = await chrome.storage.local.get(["allSites", "overrides"]);

    function display() {
        global.checked = allSites;
        site.disabled = !host;
        site.checked = Boolean(host && (overrides[host] ?? allSites));
    }
    global.onchange = async () => {
        allSites = global.checked;
        await chrome.storage.local.set({allSites});
        display();
    };
    site.onchange = async () => {
        if (site.checked === allSites) delete overrides[host];
        else overrides[host] = site.checked;
        await chrome.storage.local.set({overrides});
        display();
    };
    display();
})();
