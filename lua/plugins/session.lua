-- Restores the files, windows and cursor positions of a folder when Neovim starts in it. lua/user/session.lua decides
-- when, and what a new folder looks like. The file tree is never part of it.

---@type LazySpec
return {
  "stevearc/resession.nvim",
  lazy = false,
  init = function() require("user.session").enter_folder_argument() end,
  config = function()
    local session = require "user.session"
    require("resession").setup {
      buf_filter = session.is_saved_file,
      extensions = { file_order = {}, folds = {} },
      -- The usual ones without 'cmdheight', which would leave empty rows below the status line, and without those of
      -- a diff, which is not restored
      options = {
        "binary",
        "bufhidden",
        "buflisted",
        "filetype",
        "modifiable",
        "readonly",
        "winfixheight",
        "winfixwidth",
      },
    }
    require("user.keep_folds").setup_session()
    session.setup()
  end,
}
