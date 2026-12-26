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
  opts = { signs = signs, signs_staged = signs },
}
