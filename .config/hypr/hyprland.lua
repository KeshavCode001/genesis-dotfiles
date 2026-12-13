-- ~/.config/hypr/hyprland.lua
-- Docs: https://wiki.hypr.land/Configuring/Start/

---- MY PROGRAMS ----

mainMod = "SUPER"
terminal = "kitty"
menu = "rofi -show drun"
fileManager = "dolphin"
browser = "vivaldi"

-- Overrides written by Quickshell (Settings > Configs): mainMod, browser.
-- Must load before keybinds.lua, which reads these globals when binding.
do
	local f = os.getenv("HOME") .. "/.config/quickshell/state/prefs.lua"
	local fh = io.open(f, "r")
	if fh then
		fh:close()
		local ok, err = pcall(dofile, f)
		if not ok then
			print("state/prefs.lua failed: " .. tostring(err))
		end
	end
end

---- AUTOSTART ----

hl.on("hyprland.start", function()
	-- hl.exec_cmd("dunst") replaced with quickshell
	hl.exec_cmd("systemctl --user start hyprpolkitagent")
	hl.exec_cmd("nm-applet")
	hl.exec_cmd("wl-paste --type text --watch cliphist store")
	hl.exec_cmd("wl-paste --type image --watch cliphist store")
	hl.exec_cmd("awww-daemon --no-cache")
	hl.exec_cmd("~/.config/hypr/scripts/wallpaper-restore.sh")
	hl.exec_cmd("~/.config/hypr/scripts/live-wallpaper-pause.sh")
	hl.exec_cmd(
		"systemctl --user import-environment WAYLAND_DISPLAY HYPRLAND_INSTANCE_SIGNATURE && systemctl --user start 43pr-pokemon.path 43pr-pokemon.timer"
	)
	hl.exec_cmd("sleep 1 && QSG_RENDER_LOOP=basic QS_ICON_THEME=Papirus qs -n")
	hl.exec_cmd("bash ~/.config/quickshell/upstream/launch.sh start")
end)

---- ENVIRONMENT VARIABLES ----

hl.env("XCURSOR_SIZE", "22")
local cursorData = os.getenv("XDG_DATA_HOME") or (os.getenv("HOME") .. "/.local/share")
local glassCursor = io.open(cursorData .. "/icons/Genesis-Glass/manifest.hl")
if glassCursor then
	glassCursor:close()
	hl.env("XCURSOR_THEME", "Genesis-Glass")
	hl.env("HYPRCURSOR_THEME", "Genesis-Glass")
	hl.env("HYPRCURSOR_SIZE", "22")
end
hl.env("QT_QPA_PLATFORM", "wayland")
hl.env("MOZ_ENABLE_WAYLAND", "1")

---- INPUT ----

hl.config({
	input = {
		kb_layout = "us",
		follow_mouse = 1,
		sensitivity = 0.5,
		touchpad = {
			natural_scroll = false,
			tap_to_click = true,
		},
	},
})

-- LAYOUT
hl.config({
	dwindle = { preserve_split = true },
})
hl.config({
	master = { new_status = "master" },
})

-- MISC
hl.config({
	misc = {
		disable_hyprland_logo = true,
		disable_splash_rendering = true,
		disable_watchdog_warning = true,
	},
})

local f = os.getenv("HOME") .. "/.config/quickshell/state/devices.lua"
if io.open(f, "r") then
	dofile(f)
end

---- SPLIT-OUT FILES ----

require("monitors")
require("keybinds")
require("look")
do
	local f = os.getenv("HOME") .. "/.config/quickshell/state/look.lua"
	local fh = io.open(f, "r")
	if fh then
		fh:close()
		local ok, err = pcall(dofile, f)
		if not ok then
			print("state/look.lua failed: " .. tostring(err))
		end
	end
end
require("rules")
do
	local cache = os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")
	local waybarRules = loadfile(cache .. "/43pr/waybar/blur.lua")
	if waybarRules then
		waybarRules()
	end
end

-- HyprMod managed settings
require("hyprland-gui")

-- Let applications follow the same XDG choice as Super+B.
hl.env("BROWSER", "python3 " .. os.getenv("HOME") .. "/.config/hypr/scripts/default-browser.py")

hl.config({ decoration = { motion_blur = { enabled = true, samples = 32 } } })

do
	local cache = os.getenv("XDG_CACHE_HOME") or (os.getenv("HOME") .. "/.cache")
    local opacityFile = io.open(cache .. "/43pr/waybar/window-opacity", "r")
    if opacityFile then
        local opacity = tonumber(opacityFile:read("*l"))
        opacityFile:close()
        if opacity and opacity >= 0.2 and opacity <= 1 then
            hl.config({ decoration = { active_opacity = opacity, inactive_opacity = opacity } })
        end
    end

	local themeType = loadfile(cache .. "/43pr/waybar/theme-type.lua")
	if themeType then
		themeType()
	end
end
