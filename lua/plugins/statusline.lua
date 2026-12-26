-- The line at the bottom: mode, Git branch, file, then errors and the cursor position.

---@type LazySpec
return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  opts = {
    sections = {
      lualine_a = { "mode" },
      lualine_b = { "branch" },
      lualine_c = { { "filename", path = 1 } }, -- 1: with its folder, from where Neovim was started
      lualine_x = { "diagnostics" },
      lualine_y = {},
      lualine_z = { "location" },
    },
  },
}
