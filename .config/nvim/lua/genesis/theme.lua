local palette_path = (vim.env.XDG_CACHE_HOME or vim.fn.expand("~/.cache")) .. "/43pr/effective-palette.json"
local roles = {
  ui = {
    base = "bg", inactive_base = "bg_panel", tool = "bg_panel", float = "bg_card",
    statusline = "bg_panel", tabline = "bg_panel", split = "border", border = "border",
    winbar = "fg_dim", text = "fg", text_active = "fg", text_inactive = "fg_dim",
    text_match = "accent", accent = "accent", title = "accent", scrollbar = "accent",
    current_line = "bg_hover", highlight = "bg_hover", prompt = "bg_card",
    selection = "selection_bg", menu_selection = "selection_bg",
    red = "term1", green = "term2", yellow = "term3", blue = "term4",
    purple = "term5", cyan = "term6", orange = "term11",
  },
  syntax = {
    text = "fg", comment = "fg_muted", mute = "fg_dim",
    red = "term1", green = "term2", yellow = "term3", blue = "term4",
    purple = "term5", cyan = "term6", orange = "term11",
  },
}

local function read_palette()
  local ok, lines = pcall(vim.fn.readfile, palette_path)
  if not ok then return end
  local raw = table.concat(lines, "\n")
  local valid, colors = pcall(vim.json.decode, raw)
  if valid and type(colors) == "table" then return colors, raw end
end

local function overrides(colors)
  local palette = {}
  for group, entries in pairs(roles) do
    palette[group] = {}
    for name, role in pairs(entries) do
      local color = colors[role]
      if type(color) == "string" and color:match("^#%x%x%x%x%x%x$") then
        palette[group][name] = color
      end
    end
  end
  return palette
end

return {
  {
    "AstroNvim/astrotheme",
    config = function(_, opts)
      local theme = require "astrotheme"
      local previous
      local function update(force)
        local colors, raw = read_palette()
        if force or (raw and raw ~= previous) then
          previous = raw
          local settings = vim.deepcopy(opts)
          if colors then
            local palette = overrides(colors)
            settings.palettes = vim.tbl_deep_extend("force", settings.palettes or {}, {
              astrodark = palette, astrolight = palette,
            })
          end
          theme.setup(settings)
          return true
        end
      end

      update(true)
      local function reload(force)
        if (vim.g.colors_name == "astrodark" or vim.g.colors_name == "astrolight") and update(force) then
          vim.cmd.colorscheme "astrotheme"
        end
      end
      vim.api.nvim_create_user_command("ToxicThemeReload", function() reload(true) end, {})
      vim.api.nvim_create_autocmd("FocusGained", { callback = function() reload(false) end })
      vim.api.nvim_create_autocmd("UIEnter", {
        once = true,
        callback = function()
          local timer = vim.uv.new_timer()
          timer:start(750, 750, vim.schedule_wrap(function() reload(false) end))
          vim.api.nvim_create_autocmd("VimLeavePre", {
            once = true,
            callback = function() timer:close() end,
          })
        end,
      })
    end,
  },
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      opts.dashboard.preset.header = "T O X I C   V I M"
    end,
  },
  {
    "AstroNvim/astrocore",
    opts = { options = { opt = { title = true, titlestring = "Toxic Vim — %t" } } },
  },
}
