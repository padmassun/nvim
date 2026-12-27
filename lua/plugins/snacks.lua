-- Small tools that other parts of this config use: the lists and the floating window of Claude, messages that
-- disappear by themselves, the lazygit window, and fast opening of very large files. Everything else in snacks.nvim
-- stays off.

---@type LazySpec
return {
  "folke/snacks.nvim",
  lazy = false,
  priority = 900,
  keys = {
    {
      "<Leader>gg",
      function()
        if vim.fn.executable "lazygit" == 0 then
          vim.notify("lazygit is not installed, see README.md", vim.log.levels.WARN)
          return
        end
        require("snacks").lazygit()
      end,
      desc = "Open lazygit",
    },
  },
  opts = {
    -- In the colors of the theme. "e" in lazygit opens the file in this Neovim.
    lazygit = {
      theme = {
        optionsTextColor = { fg = "Normal" }, -- the keys in the bottom line
        cherryPickedCommitFgColor = { fg = "Cursor" }, -- dark, to be readable on orange
        -- snacks changes color 241 of the terminal itself, also for other programs. Without a color, it does not.
        [241] = { fg = "UserNoColor" },
      },
      win = {
        border = "single",
        backdrop = false,
        keys = { term_normal = false }, -- pressing Esc twice goes back twice in lazygit
      },
    },
    bigfile = { enabled = true }, -- no treesitter, folds and language servers in very large files
    picker = { enabled = true, ui_select = true },
    notifier = { enabled = true },
  },
}
