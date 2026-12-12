-- ~/.config/hypr/look.lua
---- LOOK AND FEEL ----
local colors = { active = "rgba(FFFFFFFF)", inactive = "rgba(33333366)" }
local ok, c = pcall(dofile, os.getenv("HOME") .. "/.config/hypr/colors.lua")
if ok and type(c) == "table" then
	colors = c
end

local home = os.getenv("HOME")
local screenShader = home .. "/.config/hypr/scripts/screen-sharpen.frag"
local cache = (os.getenv("XDG_CACHE_HOME") or home .. "/.cache") .. "/43pr"
local levelFile = io.open(cache .. "/display-brightness", "r")
if levelFile then
    local level = levelFile:read("*n")
    levelFile:close()
    if level and level >= 5 and level < 100 then
        local path = cache .. "/screen-brightness-" .. math.floor(level) .. ".frag"
        local dimmedShader = io.open(path, "r")
        if dimmedShader then
            dimmedShader:close()
            screenShader = path
        end
    end
end

hl.config({ render = { expand_undersized_textures = false } })
hl.config({
	general = {
		gaps_in = 4,
		gaps_out = {
			top = 5,
			right = 8,
			bottom = 8,
			left = 8,
		},
		border_size = 1,
		col = {
			active_border = colors.active,
			inactive_border = colors.inactive,
		},
		resize_on_border = true,
		allow_tearing = true,
		layout = "dwindle",
	},
	decoration = {
		screen_shader = screenShader,
		rounding = 8,
		blur = {
			enabled = true,
			size = 1,
			passes = 1,
			vibrancy = 0.15,
		},
		shadow = {
			enabled = true,
			range = 1,
			render_power = 2,
		},
	},
	animations = {
		enabled = true,
	},
})

hl.curve("easeOut", { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.0 } } })

hl.curve("genesisMotion", { type = "bezier", points = { {0.22, 0.70}, {0.14, 1.0} } })
hl.animation({ leaf = "windows", enabled = true, speed = 5, bezier = "easeOut" })
hl.animation({ leaf = "windowsIn", enabled = true, speed = 5, bezier = "genesisMotion", style = "slide" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 5, bezier = "genesisMotion", style = "slide" })
hl.animation({ leaf = "windowsMove", enabled = true, speed = 5, bezier = "genesisMotion" })
hl.animation({ leaf = "border", enabled = true, speed = 5, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 4, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 6, bezier = "genesisMotion", style = "slidefadevert" }) -- styles: "slide", "slidefade", "slidevert", "slidefadevert"
