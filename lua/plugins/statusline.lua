-- The line at the bottom: mode, Git branch, file, then Claude's usage, errors and the cursor position. In a list, a box or
-- a diff, the file is the selected or compared one, with its full path (lua/user/shown_path.lua).

local function is_path_shown() return require("user.shown_path").is_shown() end

---@type LazySpec
return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  init = function() require("user.claude_status").start_reading() end,
  opts = {
    sections = {
      lualine_a = { "mode" },
      lualine_b = { "branch" },
      lualine_c = {
        { function() return require("user.shown_path").component() end, cond = is_path_shown },
        -- 1: with its folder, from where Neovim was started
        { "filename", path = 1, cond = function() return not is_path_shown() end },
      },
      lualine_x = { function() return require("user.claude_status").component() end, "diagnostics" },
      lualine_y = {},
      lualine_z = { "location" },
    },
  },
}
