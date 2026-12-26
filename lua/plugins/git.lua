-- Git changes as colored bars left of the line numbers: green added, purple changed, red removed.

local bar = { text = "▎" }
local signs = {
  add = bar,
  change = bar,
  delete = bar,
  topdelete = bar,
  changedelete = bar,
  untracked = bar,
}

---@type LazySpec
return {
  "lewis6991/gitsigns.nvim",
  event = { "BufReadPost", "BufNewFile" },
  enabled = vim.fn.executable "git" == 1,
  keys = {
    { "]g", "<Cmd>Gitsigns nav_hunk next<CR>", desc = "Next Git change" },
    { "[g", "<Cmd>Gitsigns nav_hunk prev<CR>", desc = "Previous Git change" },
    { "<Leader>gp", "<Cmd>Gitsigns preview_hunk_inline<CR>", desc = "Preview Git change" },
    { "<Leader>gr", "<Cmd>Gitsigns reset_hunk<CR>", desc = "Undo Git change" },
  },
  opts = { signs = signs, signs_staged = signs },
}
