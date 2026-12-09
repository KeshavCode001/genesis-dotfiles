// The embedded Dark Reader build wraps sendMessage and drops its Promise.
const requestMatugenPalette = chrome.runtime.sendMessage.bind(chrome.runtime);
