local function palette_path()
  return (vim.env.XDG_CACHE_HOME or vim.fn.expand("~/.cache")) .. "/43pr/effective-palette.json"
end

local function wallpaper_palette()
  local ok, lines = pcall(vim.fn.readfile, palette_path())
  if not ok then return {} end
  local decoded, palette = pcall(vim.json.decode, table.concat(lines, "\n"))
  return decoded and type(palette) == "table" and palette or {}
end

return {
  {
    "folke/tokyonight.nvim",
    opts = {
      on_colors = function(colors)
        local palette = wallpaper_palette()
        local roles = {
          bg = "bg", bg_dark = "bg_panel", bg_float = "bg_panel", bg_popup = "bg_card",
          bg_sidebar = "bg_panel", bg_highlight = "bg_hover", bg_visual = "selection_bg",
          fg = "fg", fg_dark = "fg_dim", fg_float = "fg", fg_sidebar = "fg_dim",
          comment = "fg_muted", border = "border", border_highlight = "accent",
          blue = "qs_accent", cyan = "qs_accent2", magenta = "qs_accent2",
          purple = "qs_accent2", green = "qs_ok", red = "qs_danger",
          error = "qs_danger", info = "qs_accent", hint = "qs_accent2",
        }
        for key, role in pairs(roles) do
          local value = palette[role]
          if type(value) == "string" and value:match("^#%x%x%x%x%x%x$") then
            colors[key] = value
          end
        end
      end,
      cache = false,
    },
  },
  {
    "LazyVim/LazyVim",
    opts = { colorscheme = "tokyonight" },
    init = function()
      vim.opt.title = true
      vim.opt.titlestring = "Toxic Vim — %t"
      local function reload()
        if (vim.g.colors_name or ""):match("^tokyonight") then
          vim.cmd.colorscheme("tokyonight")
          local ok, lualine = pcall(require, "lualine")
          if ok then lualine.refresh() end
        end
      end
      vim.api.nvim_create_user_command("ToxicThemeReload", reload, {})
      vim.api.nvim_create_autocmd({ "FocusGained", "VimEnter" }, { callback = reload })
      vim.api.nvim_create_autocmd("UIEnter", {
        once = true,
        callback = function()
          local timer = vim.uv.new_timer()
          local previous
          timer:start(750, 750, vim.schedule_wrap(function()
            local stat = vim.uv.fs_stat(palette_path())
            if not stat then return end
            local version = table.concat({stat.ino, stat.mtime.sec, stat.mtime.nsec}, ":")
            if version ~= previous then
              if previous then reload() end
              previous = version
            end
          end))
          vim.api.nvim_create_autocmd("VimLeavePre", { once = true, callback = function() timer:close() end })
        end,
      })
    end,
  },
  {
    "folke/snacks.nvim",
    opts = function(_, opts)
      opts.dashboard.preset.header = "T O X I C   V I M"
      opts.dashboard.preset.keys = vim.tbl_filter(function(entry)
        return entry.desc ~= "LazyVim News"
      end, opts.dashboard.preset.keys or {})
    end,
  },
}
