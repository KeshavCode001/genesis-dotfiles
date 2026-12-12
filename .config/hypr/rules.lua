-- Docs: https://wiki.hypr.land/Configuring/Basics/Window-Rules/
-- To check class name, open the app and run:
-- hyprctl clients

local home = os.getenv("HOME")
local rofiBlur = loadfile(home .. "/.config/rofi/blur.lua")
local rofiAttached = loadfile(home .. "/.config/rofi/attached.lua")
local rofiSlide = rofiAttached and rofiAttached()
local cache = os.getenv("XDG_CACHE_HOME") or (home .. "/.cache")
local barConfig = io.open(cache .. "/43pr/waybar/config.json", "r")
local bottomBar = false
if barConfig then
    bottomBar = barConfig:read("*a"):match('"position"%s*:%s*"bottom"') ~= nil
    barConfig:close()
end
local terminalShell = false
local shellState = io.open(os.getenv("HOME") .. "/.config/quickshell/state/hub.json", "r")
if shellState then
    terminalShell = shellState:read("*a"):match('"themeType"%s*:%s*"terminal"') ~= nil
    shellState:close()
end
hl.layer_rule({
    match = { namespace = "^rofi$" },
    blur = rofiBlur == nil or rofiBlur(),
    ignore_alpha = 0.05,
    no_anim = terminalShell,
    animation = rofiSlide == "slide-bottom" and "slide bottom"
        or (rofiSlide == "bar" or rofiSlide == true) and (bottomBar and "slide bottom" or "slide top") or nil,
})

hl.layer_rule({
    match = { namespace = "^genesis-rofi-(reveal|attached)$" },
    blur = rofiBlur == nil or rofiBlur(),
    ignore_alpha = 0.05,
    no_anim = true,
})

hl.layer_rule({
    match = { namespace = "^43pr-island$" },
    blur = true,
    ignore_alpha = 0.15,
})

hl.layer_rule({
    match = { namespace = "^(genesis-hover-(tools|dock)|genesis-edge-toast)$" },
    blur = true,
    ignore_alpha = 0.01,
    no_anim = true,
})

hl.window_rule({
    name = "genesis-terminal-square-windows",
    match = { class = "^(io[.]genesis[.]termos|kitty|com[.]mitchellh[.]ghostty|Alacritty|foot)$" },
    rounding = 0,
})

-- Fullscreen surfaces keep their own opacity.
hl.window_rule({
    match = { class = ".*", fullscreen = true },
    opacity = "1.0 override",
})

hl.layer_rule({
    match = { namespace = "quickshell|sidepanel|43pr-cheatsheet" },
    blur = true,
    ignore_alpha = 0.01,
})
--hl.window_rule({
--    name = "brave",
--    match = { class = "^brave-browser$" },
--    opacity = "1.0 override",
--})

hl.window_rule({
    match = { class = "kitty" },
    suppress_event = "maximize",
})

hl.window_rule({
    name = "file-picker-float",
    match = { class = "^(xdg-desktop-portal-gtk)$" },
    float = true,
    center = true,
    size = "900 600",
})

hl.window_rule({
    name = "float-pavucontrol",
    match = { class = "^(pavucontrol)$" },
    float = true,
})

hl.window_rule({
    name = "float-nm-connection-editor",
    match = { class = "^(nm-connection-editor)$" },
    float = true,
})

hl.window_rule({
    name = "float-blueman-manager",
    match = { class = "^(blueman-manager)$" },
    float = true,
})

hl.window_rule({
    name = "float-open-file",
    match = { title = "^(Open File)$" },
    float = true,
})

hl.window_rule({
    name = "float-save-file",
    match = { title = "^(Save File)$" },
    float = true,
})

hl.layer_rule({
    match = { namespace = "wallpaper-picker" },
    blur = true,
    ignore_alpha = 0.95,
})
