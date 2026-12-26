-- The line at the bottom: mode, Git branch, file, then Claude's usage, errors and the cursor position.

---@type LazySpec
return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  init = function() require("user.claude_status").start_reading() end,
  opts = {
    sections = {
      lualine_a = { "mode" },
      lualine_b = { "branch" },
      lualine_c = { { "filename", path = 1 } }, -- 1: with its folder, from where Neovim was started
      lualine_x = { function() return require("user.claude_status").component() end, "diagnostics" },
      lualine_y = {},
      lualine_z = { "location" },
    },
  },
}
