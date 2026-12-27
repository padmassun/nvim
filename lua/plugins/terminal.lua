-- Terminals at the bottom. The keys are in lua/user/keybinds.lua; Ctrl+B there runs the Python file in one of them
-- (lua/user/run_python.lua).

---@type LazySpec
return {
  "akinsho/toggleterm.nvim",
  cmd = { "ToggleTerm", "TermExec" },
  opts = {
    size = 10, -- lines
    shading_factor = 2,
    highlights = {
      Normal = { link = "Normal" },
      NormalNC = { link = "NormalNC" },
      NormalFloat = { link = "NormalFloat" },
      FloatBorder = { link = "FloatBorder" },
      StatusLine = { link = "StatusLine" },
      StatusLineNC = { link = "StatusLineNC" },
      WinBar = { link = "WinBar" },
      WinBarNC = { link = "WinBarNC" },
    },
    on_create = function()
      vim.opt_local.foldcolumn = "0"
      vim.opt_local.signcolumn = "no"
    end,
  },
}
