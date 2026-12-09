---
cssclasses:
  - dashboard-layout
---

```dataviewjs
// Dashboard-Komorebi
// more dashboards → https://github.com/InlitX/Obsidian-Dashboard-Gallery

const wrap = dv.container.createDiv({ cls: 'komo-header-block' });
const hdr  = wrap.createDiv({ cls: 'komo-header' });

// ── BRAND (left) ─────────────────────────────
const brand = hdr.createDiv({ cls: 'komo-brand' });

const savedTitle  = localStorage.getItem('komo-title')  || 'KOMOREBI / GENESIS';
const savedMantra = localStorage.getItem('komo-mantra') || 'notes, thoughts & things that matter';

const titleEl = brand.createEl('div', {
    cls: 'komo-title',
    attr: { contenteditable: 'true', spellcheck: 'false', 'data-placeholder': 'KOMOREBI' }
});
titleEl.textContent = savedTitle;
titleEl.addEventListener('blur', () => {
    const v = titleEl.textContent.trim();
    if (v) localStorage.setItem('komo-title', v);
});

const mantraEl = brand.createEl('div', {
    cls: 'komo-mantra',
    attr: { contenteditable: 'true', spellcheck: 'false' }
});
mantraEl.textContent = savedMantra;
mantraEl.addEventListener('blur', () => {
    const v = mantraEl.textContent.trim();
    if (v) localStorage.setItem('komo-mantra', v);
});

// ── CLOCK (center) ────────────────────────────
const clk    = hdr.createDiv({ cls: 'komo-clock-block' });
const timeEl = clk.createDiv({ cls: 'komo-time' });
const dateEl = clk.createDiv({ cls: 'komo-date' });

function tick() {
    const now = new Date();
    const pad = n => String(n).padStart(2, '0');
    timeEl.textContent = `${pad(now.getHours())}:${pad(now.getMinutes())}:${pad(now.getSeconds())}`;
    const jpDate = now.toLocaleDateString('ja-JP', {
        year: 'numeric', month: 'long', day: 'numeric', weekday: 'long'
    });
    const enDate = now.toLocaleDateString('en-US', { month: 'short', day: 'numeric', year: 'numeric' });
    dateEl.innerHTML = `<span>${jpDate}</span><span class="komo-sep"> · </span><span class="komo-date-en">${enDate}</span>`;
}
tick();
const clockTimer = setInterval(() => {
    if (wrap.isConnected) tick();
    else clearInterval(clockTimer);
}, 1000);

// ── RIGHT — GREETING + STATS ──────────────────
const rightHdr = hdr.createDiv({ cls: 'komo-header-right' });

const HOUR = new Date().getHours();
const GREETS = [
    { h: [0,5],  jp: 'late',    en: 'Still going?' },
    { h: [5,9],  jp: 'dawn',    en: 'New day, new flow.' },
    { h: [9,13], jp: 'morning', en: 'Peak focus. Engage.' },
    { h: [13,18],jp: 'noon',    en: 'Stay in the flow.' },
    { h: [18,21],jp: 'dusk',    en: 'Review your progress.' },
    { h: [21,24],jp: 'night',   en: 'Wind down. Reflect.' }
];
const G = GREETS.find(g => HOUR >= g.h[0] && HOUR < g.h[1]) || GREETS[5];
const gEl = rightHdr.createDiv({ cls: 'komo-greeting' });
gEl.createEl('span', { cls: 'komo-greet-jp', text: G.jp });
gEl.createEl('span', { cls: 'komo-greet-en', text: G.en });

// Vault stats
const statsRow = rightHdr.createDiv({ cls: 'komo-stats-row' });
const pages  = dv.pages();
const tasks  = pages.file.tasks;
const doneN  = tasks.where(t => t.completed).length;
const openN  = tasks.where(t => !t.completed).length;

[
    { n: pages.length, l: 'notes' },
    { n: openN,        l: 'open'  },
    { n: doneN,        l: 'done'  },
].forEach(({ n, l }) => {
    const p = statsRow.createDiv({ cls: 'komo-pill' });
    p.createDiv({ cls: 'komo-pill-num', text: n.toString() });
    p.createDiv({ cls: 'komo-pill-lbl', text: l });
});

// Thin sakura divider
wrap.createDiv({ cls: 'komo-divider' });
```

```dataviewjs
// Dashboard-Komorebi
// more dashboards → https://github.com/InlitX/Obsidian-Dashboard-Gallery

const wrap  = dv.container.createDiv({ cls: 'komo-grid-block' });
const grid  = wrap.createDiv({ cls: 'komo-grid' });

// ══════════════════════════════════════════════
//  LEFT COLUMN
// ══════════════════════════════════════════════
const colL = grid.createDiv({ cls: 'komo-col-left' });

// ── FOCUS CARD ───────────────────────────────
const focusCard = colL.createDiv({ cls: 'komo-card' });
focusCard.createDiv({ cls: 'komo-label', text: "today's goal" });

const focusEl = focusCard.createEl('div', {
    cls: 'komo-focus',
    attr: { contenteditable: 'true', spellcheck: 'false', placeholder: 'define your focus...' }
});
focusEl.textContent = localStorage.getItem('komo-focus') || 'do the work. trust the process.';
focusEl.addEventListener('blur', () => {
    localStorage.setItem('komo-focus', focusEl.textContent.trim());
});

// ── SYSTEM CARD ──────────────────────────────
const sysCard = colL.createDiv({ cls: 'komo-card komo-sys-card' });
sysCard.createDiv({ cls: 'komo-label', text: 'system' });

const ACTIONS = [
    { icon: 'calendar',    lbl: 'daily',   em: '📅' },
    { icon: 'search',      lbl: 'search',  cmd: 'global-search:open',        em: '🔍' },
    { icon: 'share-2',     lbl: 'graph',   cmd: 'graph:open',                em: '🕸' },
    { icon: 'file-plus',   lbl: 'new',     cmd: 'file-explorer:new-file',    em: '＋' },
    { icon: 'zap',         lbl: 'inbox',      em: '⚡' },
    { icon: 'terminal',    lbl: 'cmds',    cmd: 'command-palette:open',      em: '⌘' },
];

const actGrid = sysCard.createDiv({ cls: 'komo-act-grid' });
ACTIONS.forEach(a => {
    const btn = actGrid.createDiv({ cls: 'komo-act-btn' });
    const ico = btn.createDiv({ cls: 'komo-act-icon' });
    try { setIcon(ico, a.icon); } catch(e) { ico.textContent = a.em; }
    btn.createDiv({ cls: 'komo-act-lbl', text: a.lbl });
    btn.addEventListener('click', () => {
        if (a.lbl === 'inbox') {
            void app.workspace.openLinkText('Inbox.md', '', false);
            return;
        }
        if (a.lbl === 'daily') {
            const today = new Date();
            const dateStr = moment(today).format('YYYY-MM-DD');
            const fileName = dateStr + '.md';
            const existingFile = app.vault.getAbstractFileByPath(fileName);
            if (existingFile) {
                app.workspace.openLinkText(fileName, '', false);
                new Notice('📅 Opened: ' + fileName);
            } else {
                app.vault.create(fileName, '# ' + today.toLocaleDateString() + '\n\n').then(() => {
                    app.workspace.openLinkText(fileName, '', false);
                    new Notice('📅 Created: ' + fileName);
                });
            }
            return;
        }
        try {
            if (!app.commands.commands[a.cmd]) {
                if (a.lbl === 'quick') new Notice('⚡ QuickAdd plugin not installed');
                else new Notice(`Command "${a.lbl}" not available`);
                return;
            }
            app.commands.executeCommandById(a.cmd);
        } catch(e) {
            new Notice(`Failed to run: ${a.lbl}`);
        }
    });
});

// ── WEATHER WIDGET (BIG) ─────────────────────
const weatherCard = colL.createDiv({ cls: 'komo-card komo-weather-card komo-big-widget' });
weatherCard.createDiv({ cls: 'komo-label', text: 'weather' });
const weatherContent = weatherCard.createDiv({ cls: 'komo-weather-content' });
const refreshWeather = weatherCard.createEl('button', { text: 'Refresh', cls: 'komo-modal-btn' });
async function renderWeather() {
    const latitude = localStorage.getItem('genesis-weather-latitude');
    const longitude = localStorage.getItem('genesis-weather-longitude');
    if (latitude === null || longitude === null) {
        weatherContent.textContent = 'Set coordinates to show local weather.';
        return;
    }
    refreshWeather.disabled = true;
    weatherContent.textContent = 'Loading weather…';
    try {
        const query = new URLSearchParams({ latitude, longitude, current: 'temperature_2m,apparent_temperature,weather_code', timezone: 'auto' });
        const url = 'https://api.open-meteo.com/v1/forecast?' + query;
        const response = await fetch(url, { signal: AbortSignal.timeout(10000) });
        if (!response.ok) throw new Error('Weather request failed');
        const { current } = await response.json();
        const code = current.weather_code;
        const [icon, label] = code === 0 ? ['☀', 'Clear'] : code <= 3 ? ['☁', 'Cloudy']
            : code <= 48 ? ['🌫', 'Fog'] : code >= 95 ? ['⚡', 'Thunderstorms']
            : ((code >= 71 && code <= 77) || code === 85 || code === 86) ? ['❄', 'Snow'] : ['🌧', 'Rain or drizzle'];
        weatherContent.replaceChildren();
        const row = weatherContent.createDiv({ cls: 'komo-weather-main-big' });
        row.createDiv({ cls: 'komo-weather-big-icon', text: icon });
        row.createDiv({ cls: 'komo-weather-temp-big', text: Math.round(current.temperature_2m) + '°C' });
        weatherContent.createDiv({ cls: 'komo-weather-desc-big', text: label + ' · Feels like ' + Math.round(current.apparent_temperature) + '°C' });
    } catch {
        weatherContent.textContent = 'Weather unavailable. Try Refresh.';
    } finally {
        refreshWeather.disabled = false;
    }
}
const coordinates = weatherCard.createEl('form');
const latitudeInput = coordinates.createEl('input', { attr: { type: 'number', step: 'any', min: '-90', max: '90', placeholder: 'Latitude', 'aria-label': 'Latitude', required: '' } });
const longitudeInput = coordinates.createEl('input', { attr: { type: 'number', step: 'any', min: '-180', max: '180', placeholder: 'Longitude', 'aria-label': 'Longitude', required: '' } });
coordinates.createEl('button', { text: 'Set location', attr: { type: 'submit' } });
coordinates.addEventListener('submit', event => {
    event.preventDefault();
    localStorage.setItem('genesis-weather-latitude', latitudeInput.value);
    localStorage.setItem('genesis-weather-longitude', longitudeInput.value);
    void renderWeather();
});
refreshWeather.addEventListener('click', renderWeather);
void renderWeather();

const colC    = grid.createDiv({ cls: 'komo-col-center' });
const collection = colC.createDiv({ cls: 'komo-card komo-cards-card' });
collection.createDiv({ cls: 'komo-label', text: 'collection' });
const folderGrid = collection.createDiv({ cls: 'genesis-folder-grid' });
const folderContents = collection.createDiv({ cls: 'genesis-folder-contents' });
const illustrations = {
    School: 'M2 9l10-5 10 5-10 5z M6 11v5q6 5 12 0v-5',
    Hindi: 'M4 20l4-1L20 7l-4-4L4 15z',
    Biology: 'M4 20L15 9 M6 17C0 7 12 4 21 3c0 10-5 17-15 14z',
    Chemistry: 'M9 3h6 M10 3v7L4 20q0 1 2 1h12q2 0 2-1l-6-10V3 M7 16h10',
    Physics: 'M2 11l15-7 3 6-15 7z M12 14v7 M12 16l-5 5 M12 16l5 5',
    Sciences: 'M9 3h5v8H9z M10 11v3 M14 9q6 1 5 7q-1 4-7 4H4 M8 16h6',
    Math: 'M4 4v16h16z M8 12v4h4z',
    Design: 'M12 3a9 9 0 1 0 0 18h1a2 2 0 0 0 1-4q-1-2 2-2h3a2 2 0 0 0 2-2 9 9 0 0 0-9-10z M7 10h.1 M11 6h.1 M16 7h.1',
    English: 'M12 6v15 M12 6q-5-4-10-2v14q5-2 10 3q5-5 10-3V4q-5-2-10 2z',
    INS: 'M22 12a10 10 0 1 0-20 0 10 10 0 0 0 20 0z M2 12h20 M12 2a6 10 0 0 0 0 20 6 10 0 0 0 0-20z'
};
const folders = app.vault.getAllFolders().filter(folder => folder.path && folder.path !== '/' && folder.path !== 'Genesis artwork');
folders.sort((a, b) => a.path.localeCompare(b.path));
for (const folder of folders) {
    const card = folderGrid.createEl('button', { cls: 'genesis-folder-card', attr: { title: folder.path, 'aria-expanded': 'false' } });
    const artwork = app.vault.getFileByPath('Genesis artwork/' + folder.name + '.webp');
    if (artwork) {
        card.createEl('img', {
            cls: 'genesis-folder-image genesis-folder-art',
            attr: { src: app.vault.getResourcePath(artwork), alt: '', loading: 'lazy' }
        });
    } else {
        const icon = card.createSpan({ cls: 'genesis-folder-image', attr: { 'aria-hidden': 'true' } });
        const ns = 'http://www.w3.org/2000/svg';
        const svg = document.createElementNS(ns, 'svg');
        svg.setAttribute('viewBox', '0 0 24 24');
        const path = document.createElementNS(ns, 'path');
        path.setAttribute('d', illustrations[folder.name] || 'M3 5h6l2 2h10v13H3z');
        svg.appendChild(path);
        icon.appendChild(svg);
    }
    card.createEl('span', { text: folder.name });
    card.addEventListener('click', () => {
        const wasOpen = card.getAttribute('aria-expanded') === 'true';
        for (const button of folderGrid.children) button.setAttribute('aria-expanded', 'false');
        folderContents.replaceChildren();
        if (wasOpen) return;
        card.setAttribute('aria-expanded', 'true');
        folderContents.createEl('strong', { text: folder.path });
        const files = app.vault.getFiles().filter(file => file.path.startsWith(folder.path + '/'));
        if (!files.length) folderContents.createDiv({ text: 'This folder is empty.' });
        for (const file of files) {
            const link = folderContents.createEl('a', { text: file.basename, attr: { href: '#' } });
            link.addEventListener('click', event => {
                event.preventDefault();
                void app.workspace.getLeaf(event.ctrlKey || event.metaKey ? 'tab' : false).openFile(file);
            });
        }
    });
}

const colR = grid.createDiv({ cls: 'komo-col-right' });

// ── MINI CALENDAR (daily notes only) ─────
const calCard = colR.createDiv({ cls: 'komo-card komo-cal-card' });
calCard.createDiv({ cls: 'komo-label', text: 'calendar' });

let calY = new Date().getFullYear();
let calM = new Date().getMonth();
const calContainer = calCard.createDiv({ cls: 'komo-cal-container' });

// Get daily notes for date (only YYYY-MM-DD format)
function getDailyNotesForDate(year, month, day) {
    const dateStr = `${year}-${String(month+1).padStart(2,'0')}-${String(day).padStart(2,'0')}`;
    const notes = [];

    const allFiles = app.vault.getMarkdownFiles();
    allFiles.forEach(f => {
        // Only match exact date format YYYY-MM-DD
        if (f.basename === dateStr) {
            notes.push({ name: f.basename, path: f.path, type: 'daily' });
        }
    });

    return notes;
}

function renderCal() {
    calContainer.innerHTML = '';

    // Navigation
    const nav  = calContainer.createDiv({ cls: 'komo-cal-nav' });
    const prev = nav.createDiv({ cls: 'komo-cal-nav-btn', text: '‹' });
    nav.createDiv({
        cls: 'komo-cal-month-label',
        text: new Date(calY, calM).toLocaleDateString('en-US', { year: 'numeric', month: 'long' })
    });
    const next = nav.createDiv({ cls: 'komo-cal-nav-btn', text: '›' });

    prev.addEventListener('click', () => { if(calM===0){calM=11;calY--;}else calM--; renderCal(); });
    next.addEventListener('click', () => { if(calM===11){calM=0;calY++;}else calM++; renderCal(); });

    // Day headers (English, Sun–Sat)
    const hdrG = calContainer.createDiv({ cls: 'komo-cal-grid' });
    ['Su','Mo','Tu','We','Th','Fr','Sa'].forEach(d => hdrG.createDiv({ cls: 'komo-cal-dh', text: d }));

    // Day cells
    const dayG     = calContainer.createDiv({ cls: 'komo-cal-grid' });
    const firstDay = new Date(calY, calM, 1).getDay();   // 0=Sun
    const dim      = new Date(calY, calM + 1, 0).getDate();
    const now      = new Date();

    for (let i = 0; i < firstDay; i++) {
        dayG.createDiv({ cls: 'komo-cal-cell empty' });
    }
    for (let d = 1; d <= dim; d++) {
        const isToday = d === now.getDate() && calM === now.getMonth() && calY === now.getFullYear();
        const cell    = dayG.createDiv({ cls: `komo-cal-cell ${isToday ? 'today' : ''}` });

        // Day number
        const dayNum = cell.createDiv({ cls: 'komo-cal-day-num', text: String(d) });

        // Check for daily notes on this day
        const notes = getDailyNotesForDate(calY, calM, d);

        // Add pink dot if there are daily notes
        if (notes.length > 0) {
            const dotContainer = cell.createDiv({ cls: 'komo-cal-dots' });
            const dotsToShow = Math.min(notes.length, 3);
            for (let i = 0; i < dotsToShow; i++) {
                dotContainer.createDiv({ cls: 'komo-cal-dot' });
            }
        }

        // Click handler - show notes popup
        cell.addEventListener('click', (e) => {
            if (notes.length > 0) {
                showNotesPopup(e, notes, d, calY, calM);
            } else {
                // Try to open daily note
                const ds = `${calY}-${String(calM+1).padStart(2,'0')}-${String(d).padStart(2,'0')}`;
                const file = app.vault.getMarkdownFiles().find(f => f.basename === ds);
                if (file) {
                    app.workspace.openLinkText(file.path, '', false);
                } else if (isToday) {
                    try { app.commands.executeCommandById('daily-notes:goto-today'); }
                    catch(e) { new Notice(`No note for ${ds}`); }
                } else {
                    new Notice(`No daily note for ${ds}`);
                }
            }
        });
    }
}

function showNotesPopup(e, notes, day, year, month) {
    document.querySelector('.komo-cal-popup')?.remove();

    const popup = document.body.createDiv({ cls: 'komo-cal-popup' });
    popup.style.left = `${e.clientX}px`;
    popup.style.top = `${e.clientY + 20}px`;

    const header = popup.createDiv({ cls: 'komo-cal-popup-header' });
    const dateStr = `${year}-${String(month+1).padStart(2,'0')}-${String(day).padStart(2,'0')}`;
    header.textContent = dateStr;

    const list = popup.createDiv({ cls: 'komo-cal-popup-list' });
    if (notes.length > 3) {
        list.style.maxHeight = '120px';
        list.style.overflowY = 'auto';
    }

    notes.forEach(note => {
        const item = list.createDiv({ cls: 'komo-cal-popup-item' });
        item.createDiv({ cls: 'komo-cal-popup-dot' });
        item.createDiv({ cls: 'komo-cal-popup-name', text: note.name });
        item.addEventListener('click', () => {
            app.workspace.openLinkText(note.path, '', false);
            popup.remove();
        });
    });

    setTimeout(() => {
        document.addEventListener('click', function closePopup(e) {
            if (!popup.contains(e.target)) {
                popup.remove();
                document.removeEventListener('click', closePopup);
            }
        });
    }, 10);
}

renderCal();

// ── POMODORO TIMER ──────────────────────────
const pomodoroCard = colR.createDiv({ cls: 'komo-card komo-pomodoro-card' });
pomodoroCard.createDiv({ cls: 'komo-label', text: 'pomodoro' });

const pomodoroContainer = pomodoroCard.createDiv({ cls: 'komo-pomodoro' });

// Load settings
let pomoTime = parseInt(localStorage.getItem('komo-pomo-time') || '25');
let pomoBreak = parseInt(localStorage.getItem('komo-pomo-break') || '5');
let pomoCount = parseInt(localStorage.getItem('komo-pomo-count') || '0');
let pomoState = localStorage.getItem('komo-pomo-state') || 'idle'; // idle, running, paused, break
let pomoRemaining = parseInt(localStorage.getItem('komo-pomo-remaining') || (pomoTime * 60));
let pomoInterval = null;

function formatTime(seconds) {
    const m = Math.floor(seconds / 60);
    const s = seconds % 60;
    return `${String(m).padStart(2, '0')}:${String(s).padStart(2, '0')}`;
}

function renderPomodoro() {
    pomodoroContainer.innerHTML = '';

    // Timer display
    const timerDisplay = pomodoroContainer.createDiv({ cls: 'komo-pomo-timer' });
    timerDisplay.textContent = formatTime(pomoRemaining);

    // Progress bar
    const totalTime = pomoState === 'break' ? (pomoBreak * 60) : (pomoTime * 60);
    const progress = ((totalTime - pomoRemaining) / totalTime) * 100;
    const progressBar = pomodoroContainer.createDiv({ cls: 'komo-pomo-progress' });
    const progressFill = progressBar.createDiv({ cls: 'komo-pomo-progress-fill' });
    progressFill.style.width = `${progress}%`;
    progressFill.style.background = pomoState === 'break' ? 'var(--komo-green)' : 'var(--komo-sakura)';

    // Status
    const statusText = pomodoroContainer.createDiv({ cls: 'komo-pomo-status' });
    if (pomoState === 'idle') statusText.textContent = 'ready to focus';
    else if (pomoState === 'running') statusText.textContent = 'focusing...';
    else if (pomoState === 'paused') statusText.textContent = 'paused';
    else if (pomoState === 'break') statusText.textContent = 'break time';

    // Controls
    const controls = pomodoroContainer.createDiv({ cls: 'komo-pomo-controls' });

    const startBtn = controls.createDiv({ cls: 'komo-pomo-btn komo-pomo-btn-primary', text: pomoState === 'running' ? '⏸' : '▶' });
    const resetBtn = controls.createDiv({ cls: 'komo-pomo-btn', text: '↺' });
    const settingsBtn = controls.createDiv({ cls: 'komo-pomo-btn', text: '⚙' });

    // Today's count
    const countDisplay = pomodoroContainer.createDiv({ cls: 'komo-pomo-count' });
    countDisplay.textContent = `today: ${pomoCount} pomodoros`;

    startBtn.addEventListener('click', () => {
        if (pomoState === 'running') {
            pausePomodoro();
        } else {
            startPomodoro();
        }
        renderPomodoro();
    });

    resetBtn.addEventListener('click', () => {
        resetPomodoro();
        renderPomodoro();
    });

    settingsBtn.addEventListener('click', showPomodoroSettings);
}

function startPomodoro() {
    pomoState = pomoState === 'break' ? 'break' : 'running';
    localStorage.setItem('komo-pomo-state', pomoState);

    pomoInterval = setInterval(() => {
        pomoRemaining--;
        localStorage.setItem('komo-pomo-remaining', pomoRemaining);

        if (pomoRemaining <= 0) {
            completePomodoro();
        }
        renderPomodoro();
    }, 1000);
}

function pausePomodoro() {
    pomoState = 'paused';
    localStorage.setItem('komo-pomo-state', pomoState);
    if (pomoInterval) {
        clearInterval(pomoInterval);
        pomoInterval = null;
    }
}

function resetPomodoro() {
    if (pomoInterval) {
        clearInterval(pomoInterval);
        pomoInterval = null;
    }
    pomoState = 'idle';
    pomoRemaining = pomoTime * 60;
    localStorage.setItem('komo-pomo-state', pomoState);
    localStorage.setItem('komo-pomo-remaining', pomoRemaining);
}

function completePomodoro() {
    if (pomoInterval) {
        clearInterval(pomoInterval);
        pomoInterval = null;
    }

    if (pomoState === 'break') {
        // Break finished, back to work
        pomoState = 'idle';
        pomoRemaining = pomoTime * 60;
        new Notice('Break finished! Ready to focus?');
    } else {
        // Work finished, start break
        pomoCount++;
        localStorage.setItem('komo-pomo-count', pomoCount);
        pomoState = 'break';
        pomoRemaining = pomoBreak * 60;
        new Notice('Pomodoro complete! Take a break 🌸');
    }

    localStorage.setItem('komo-pomo-state', pomoState);
    localStorage.setItem('komo-pomo-remaining', pomoRemaining);
}

function showPomodoroSettings() {
    const overlay = document.body.createDiv({ cls: 'komo-modal-overlay' });
    const modal = overlay.createDiv({ cls: 'komo-modal' });

    modal.createDiv({ cls: 'komo-modal-title', text: 'pomodoro settings' });

    const form = modal.createDiv({ cls: 'komo-card-form' });

    const workRow = form.createDiv({ cls: 'komo-form-row' });
    workRow.createEl('label', { text: 'work time (minutes)' });
    const workInput = workRow.createEl('input', {
        cls: 'komo-modal-search',
        type: 'number',
        attr: { value: pomoTime, min: '1', max: '60' }
    });

    const breakRow = form.createDiv({ cls: 'komo-form-row' });
    breakRow.createEl('label', { text: 'break time (minutes)' });
    const breakInput = breakRow.createEl('input', {
        cls: 'komo-modal-search',
        type: 'number',
        attr: { value: pomoBreak, min: '1', max: '30' }
    });

    const btns = modal.createDiv({ cls: 'komo-modal-btns' });
    const cancelBtn = btns.createEl('button', { cls: 'komo-modal-btn komo-btn-cancel', text: 'cancel' });
    const saveBtn = btns.createEl('button', { cls: 'komo-modal-btn komo-btn-save', text: 'save' });

    cancelBtn.addEventListener('click', () => overlay.remove());
    saveBtn.addEventListener('click', () => {
        pomoTime = parseInt(workInput.value) || 25;
        pomoBreak = parseInt(breakInput.value) || 5;
        localStorage.setItem('komo-pomo-time', pomoTime);
        localStorage.setItem('komo-pomo-break', pomoBreak);

        // Reset if idle
        if (pomoState === 'idle' || pomoState === 'paused') {
            pomoRemaining = pomoTime * 60;
            localStorage.setItem('komo-pomo-remaining', pomoRemaining);
        }

        renderPomodoro();
        overlay.remove();
    });

    overlay.addEventListener('click', e => { if (e.target === overlay) overlay.remove(); });
}

// Resume if was running
if (pomoState === 'running') {
    startPomodoro();
}

renderPomodoro();
```

```dataviewjs
// Dashboard-Komorebi
// more dashboards → https://github.com/InlitX/Obsidian-Dashboard-Gallery

const wrap = dv.container.createDiv({ cls: 'komo-bottom-block' });

// Create bottom row with 2 columns
const bottomRow = wrap.createDiv({ cls: 'komo-bottom-row' });

// ══════════════════════════════════════════════
//  LEFT: HABIT TRACKER
// ══════════════════════════════════════════════
const habitCard = bottomRow.createDiv({ cls: 'komo-card komo-habit-card' });

// Header
const habitHdr = habitCard.createDiv({ cls: 'komo-habit-hdr' });
habitHdr.createDiv({ cls: 'komo-label', text: 'habits' });
const addBtn   = habitHdr.createDiv({ cls: 'komo-add-habit-btn', text: '+ add' });

let habits = JSON.parse(localStorage.getItem('komo-habits') || '[]');

const habitGrid = habitCard.createDiv({ cls: 'komo-habit-grid' });

// Week header row — rendered inside each column by renderHabits()

// Bio bar elements
const bioRow     = habitCard.createDiv({ cls: 'komo-bio-row' });
const bioLbl     = bioRow.createDiv({ cls: 'komo-bio-lbl', text: '○ starting' });
const bioBarWrap = bioRow.createDiv({ cls: 'komo-bio-bar-wrap' });
const bioBar     = bioBarWrap.createDiv({ cls: 'komo-bio-bar' });
const bioPct     = bioRow.createDiv({ cls: 'komo-bio-pct', text: '0%' });

function calcPct(habitName) {
    let cnt = 0;
    for (let d = 1; d <= 7; d++) {
        if (localStorage.getItem(`komo-h-${habitName}-d${d}`)) cnt++;
    }
    return { cnt, pct: Math.round((cnt / 7) * 100) };
}

function updateBioBar() {
    const total = habits.length * 7;
    let done = 0;
    habits.forEach(h => {
        for (let d = 1; d <= 7; d++) {
            if (localStorage.getItem(`komo-h-${h}-d${d}`)) done++;
        }
    });
    const pct = total > 0 ? Math.round((done / total) * 100) : 0;
    bioBar.style.width = `${pct}%`;
    bioPct.textContent = `${pct}%`;
    bioLbl.textContent = pct >= 80 ? '🌸 consistent' : pct >= 50 ? '⚡ building' : '○ starting';
}

function buildHabitColumn(container, habitSubset, globalIdxOffset, compact) {
    const rowCols = compact
        ? '68px repeat(7, 18px) 28px'
        : '130px repeat(7, 28px) 40px';
    const dotSize = compact ? '14px' : '20px';
    const nameFz  = compact ? '0.63rem' : '0.73rem';
    const pctFz   = compact ? '0.56rem' : '0.63rem';
    const dayFz   = compact ? '0.5rem'  : '0.58rem';

    // Header
    const hdr = container.createDiv({ cls: 'komo-week-hdr' });
    hdr.style.cssText = `display:grid;grid-template-columns:${rowCols};align-items:center;gap:${compact?'2px':'4px'};padding:0 4px 6px;border-bottom:1px solid var(--komo-border);margin-bottom:4px;`;
    hdr.createDiv({ cls: 'komo-week-hdr-name' });
    ['Mon','Tue','Wed','Thu','Fri','Sat','Sun'].forEach(d => {
        const dh = hdr.createDiv({ cls: 'komo-week-hdr-day', text: d });
        if (compact) dh.style.fontSize = dayFz;
    });
    hdr.createDiv({ cls: 'komo-week-hdr-pct', text: '%' });

    habitSubset.forEach((habit, localIdx) => {
        const idx = globalIdxOffset + localIdx;
        const row = container.createDiv({ cls: 'komo-habit-row' });
        row.style.cssText = `display:grid;grid-template-columns:${rowCols};align-items:center;gap:${compact?'2px':'4px'};padding:3px 4px;border-radius:3px;`;

        const nameEl = row.createEl('div', { cls: 'komo-habit-name', text: habit });
        nameEl.style.fontSize = nameFz;
        nameEl.title = 'right-click to rename / delete';
        nameEl.addEventListener('contextmenu', e => { e.preventDefault(); showCtxMenu(e, idx); });

        for (let d = 1; d <= 7; d++) {
            const key = `komo-h-${habit}-d${d}`;
            const dot = row.createDiv({ cls: `komo-dot ${localStorage.getItem(key) ? 'on' : ''}` });
            if (compact) { dot.style.width = dotSize; dot.style.height = dotSize; }
            dot.addEventListener('click', () => {
                dot.classList.toggle('on');
                if (dot.classList.contains('on')) localStorage.setItem(key, '1');
                else localStorage.removeItem(key);
                const { pct: np } = calcPct(habit);
                const rowPct = row.querySelector('.komo-habit-pct');
                if (rowPct) rowPct.textContent = `${np}%`;
                updateBioBar();
            });
        }

        const { pct: initPct } = calcPct(habit);
        const pctEl = row.createDiv({ cls: 'komo-habit-pct', text: `${initPct}%` });
        if (compact) pctEl.style.fontSize = pctFz;
    });
}

function renderHabits() {
    habitGrid.innerHTML = '';

    const twoCol = habits.length > 4;

    if (twoCol) {
        // Inline styles win over CSS naturally — no !important needed
        habitGrid.style.display = 'grid';
        habitGrid.style.gridTemplateColumns = '1fr 1fr';
        habitGrid.style.gap = '0 14px';
        habitGrid.style.alignItems = 'start';
        habitGrid.style.flexDirection = '';
        const mid  = Math.ceil(habits.length / 2);
        const colA = habitGrid.createDiv({ cls: 'komo-habit-col' });
        const colB = habitGrid.createDiv({ cls: 'komo-habit-col' });
        colA.style.cssText = 'display:flex;flex-direction:column;gap:2px;min-width:0;overflow:hidden;';
        colB.style.cssText = 'display:flex;flex-direction:column;gap:2px;min-width:0;overflow:hidden;';
        buildHabitColumn(colA, habits.slice(0, mid), 0, true);
        buildHabitColumn(colB, habits.slice(mid), mid, true);
    } else {
        habitGrid.style.display = 'flex';
        habitGrid.style.flexDirection = 'column';
        habitGrid.style.gridTemplateColumns = '';
        habitGrid.style.gap = '2px';
        habitGrid.style.alignItems = '';
        buildHabitColumn(habitGrid, habits, 0, false);
    }

    updateBioBar();
}

function showHabitModal({ title, defaultValue = '', confirmText, onConfirm }) {
    const overlay = document.body.createDiv({ cls: 'komo-modal-overlay' });
    const modal = overlay.createDiv({ cls: 'komo-modal' });
    modal.createDiv({ cls: 'komo-modal-title', text: title });
    const form = modal.createDiv({ cls: 'komo-card-form' });
    const row = form.createDiv({ cls: 'komo-form-row' });
    row.createEl('label', { text: 'name' });
    const input = row.createEl('input', {
        cls: 'komo-modal-search',
        attr: { placeholder: 'habit name...', type: 'text', value: defaultValue }
    });
    const btns = modal.createDiv({ cls: 'komo-modal-btns' });
    const cancelBtn = btns.createEl('button', { cls: 'komo-modal-btn komo-btn-cancel', text: 'cancel' });
    const saveBtn   = btns.createEl('button', { cls: 'komo-modal-btn komo-btn-save', text: confirmText });
    const doSave = () => { const v = input.value.trim(); if (v) { onConfirm(v); } overlay.remove(); };
    cancelBtn.addEventListener('click', () => overlay.remove());
    saveBtn.addEventListener('click', doSave);
    input.addEventListener('keydown', e => { if (e.key === 'Enter') doSave(); });
    overlay.addEventListener('click', e => { if (e.target === overlay) overlay.remove(); });
    setTimeout(() => input.focus(), 30);
}

function showCtxMenu(e, idx) {
    document.querySelector('.komo-ctx-menu')?.remove();
    const menu = document.body.createDiv({ cls: 'komo-ctx-menu' });
    menu.style.cssText = `left:${e.clientX}px;top:${e.clientY}px;`;

    const rename = menu.createDiv({ cls: 'komo-ctx-item', text: '✎  rename' });
    rename.addEventListener('click', () => {
        menu.remove();
        showHabitModal({
            title: 'rename habit',
            defaultValue: habits[idx],
            confirmText: 'rename',
            onConfirm: (newName) => {
                for (let d = 1; d <= 7; d++) {
                    const oldKey = `komo-h-${habits[idx]}-d${d}`;
                    const newKey = `komo-h-${newName}-d${d}`;
                    const val = localStorage.getItem(oldKey);
                    if (val) { localStorage.setItem(newKey, val); localStorage.removeItem(oldKey); }
                }
                habits[idx] = newName;
                localStorage.setItem('komo-habits', JSON.stringify(habits));
                renderHabits();
            }
        });
    });

    const del = menu.createDiv({ cls: 'komo-ctx-item komo-ctx-del', text: '✕  remove' });
    del.addEventListener('click', () => {
        for (let d = 1; d <= 7; d++) localStorage.removeItem(`komo-h-${habits[idx]}-d${d}`);
        habits.splice(idx, 1);
        localStorage.setItem('komo-habits', JSON.stringify(habits));
        renderHabits();
        menu.remove();
    });

    document.addEventListener('click', () => menu.remove(), { once: true });
}

addBtn.addEventListener('click', () => {
    showHabitModal({
        title: 'add habit',
        confirmText: 'add',
        onConfirm: (name) => {
            habits.push(name);
            localStorage.setItem('komo-habits', JSON.stringify(habits));
            renderHabits();
        }
    });
});

renderHabits();

// ══════════════════════════════════════════════
//  RIGHT: MUSIC PLAYER
// ══════════════════════════════════════════════
const musicCard = bottomRow.createDiv({ cls: 'komo-card komo-music-card' });
musicCard.createDiv({ cls: 'komo-label', text: 'music' });

const trackTitle = musicCard.createDiv({ cls: 'genesis-track-title', text: 'Checking playback…' });
const trackDetails = musicCard.createDiv({ cls: 'genesis-track-details' });
const playback = musicCard.createDiv({ cls: 'genesis-playback' });
const progress = playback.createEl('progress', { attr: { 'aria-label': 'Track progress', max: '1', value: '0' } });
const timing = playback.createDiv({ cls: 'genesis-playback-time', text: '—' });
const controls = playback.createDiv({ cls: 'genesis-playback-controls' });
let player = '';

try {
    const { execFile } = require('child_process');
    function addControl(command, label, symbol) {
        const button = controls.createEl('button', {
            text: symbol,
            attr: { type: 'button', 'aria-label': label, title: label }
        });
        button.disabled = true;
        button.addEventListener('click', () => {
            if (!player) return;
            execFile('/usr/bin/playerctl', ['--player', player, command], { timeout: 3000 }, () => {
                if (!trackTitle.isConnected) return;
                clearTimeout(refreshTimer);
                refreshNowPlaying();
            });
        });
        return button;
    }
    const previous = addControl('previous', 'Previous track', '⏮');
    const toggle = addControl('play-pause', 'Play', '▶');
    const next = addControl('next', 'Next track', '⏭');

    const separator = String.fromCharCode(31);
    const format = ['status', 'title', 'artist', 'playerInstance', 'position', 'mpris:length']
        .map(field => '{{' + field + '}}').join(separator);
    let refreshTimer;
    let reading = false;

    function timeLabel(microseconds) {
        const seconds = Math.floor(microseconds / 1000000);
        return Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
    }

    function refreshNowPlaying() {
        if (reading || !trackTitle.isConnected) return;
        reading = true;
        execFile('/usr/bin/playerctl', ['-a', 'metadata', '--format', format], { timeout: 3000 }, (error, stdout) => {
            reading = false;
            if (!trackTitle.isConnected) return;
            const rows = error ? [] : stdout.trimEnd().split('\n').map(row => row.split(separator));
            const track = rows.find(row => row[0] === 'Playing' && row[1])
                || rows.find(row => row[0] === 'Paused' && row[1]);
            player = track?.[3] || '';
            trackTitle.textContent = track
                ? track[1].replace(/\.(?:mp3|flac|m4a|ogg|opus|wav)$/i, '')
                : 'Nothing playing';
            trackTitle.title = trackTitle.textContent;
            trackDetails.textContent = track?.[2] || '';
            trackDetails.title = trackDetails.textContent;

            const duration = Math.max(0, Number(track?.[5]) || 0);
            const position = Math.max(0, Math.min(duration, Number(track?.[4]) || 0));
            progress.value = duration ? position / duration : 0;
            timing.textContent = duration ? timeLabel(position) + ' / ' + timeLabel(duration) : '—';

            const playing = track?.[0] === 'Playing';
            toggle.textContent = playing ? '⏸' : '▶';
            toggle.title = playing ? 'Pause' : 'Play';
            toggle.setAttribute('aria-label', toggle.title);
            for (const button of [previous, toggle, next]) button.disabled = !player;
            refreshTimer = setTimeout(refreshNowPlaying, 750);
        });
    }
    refreshTimer = setTimeout(refreshNowPlaying, 0);
    dv.component?.register(() => clearTimeout(refreshTimer));
} catch {
    trackTitle.textContent = 'Desktop playback unavailable';
}
```
