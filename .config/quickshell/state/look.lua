-- ---- LOOK AND FEEL ----

hl.config({ render = { expand_undersized_textures = true } })
hl.config({
    general = {
        gaps_in = 6,
        gaps_out = {
            top = 24,
            right = 16,
            bottom = 16,
            left = 16,
        },
        border_size = 3,
        resize_on_border = true,
        allow_tearing = true,
        layout = "scrolling",
    },
    decoration = {
        rounding = 8,
        blur = {
            enabled = true,
            size = 5,
            passes = 2,
            noise = 0,
            contrast = 1,
            brightness = 1,
            vibrancy = 0.15,
            vibrancy_darkness = 0,
            ignore_opacity = true,
            new_optimizations = false,
            special = false,
            popups = true,
            variant = "kawase",
            proportional = false,
        },
        shadow = {
            enabled = true,
            range = 12,
            render_power = 1,
        },
    },
    animations = {
        enabled = true,
    },
})

hl.curve("easeOut", { type = "bezier", points = { {0.05, 0.9}, {0.1, 1.0} } })

hl.animation({ leaf = "windows", enabled = true, speed = 8, bezier = "easeOut" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 8, bezier = "easeOut" })
hl.animation({ leaf = "border", enabled = true, speed = 2, bezier = "default" })
hl.animation({ leaf = "fade", enabled = true, speed = 4, bezier = "default" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 4, bezier = "default", style = "slidevert" })
hl.layer_rule({ name = "qs", match = { namespace = "^(quickshell|settings|notifications|powermenu|powermenu-settings|mediaosd|mediaosd-settings|recorder-osd|todo|wheel|colorpicker|colorpicker-editor)$" }, blur = true, blur_popups = true, ignore_alpha = 0 })
hl.layer_rule({ name = "43pr-popup-system-blur", match = { namespace = "^43pr-bar-popups$" }, blur = true, ignore_alpha = 0.01 })
