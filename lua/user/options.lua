-- Basic Settings
vim.opt.number = true -- Line numbers
vim.opt.relativenumber = true -- Relative line numbers
vim.opt.cursorline = true -- Highlight current line
vim.opt.scrolloff = 5 -- Keep 5 lines above/below cursor
vim.opt.sidescrolloff = 8 -- Keep 8 columns left/right of cursor
vim.opt.wrap = false -- Don't wrap lines
vim.opt.cmdheight = 1 -- Command line height
vim.opt.spelllang = { "en" } -- Set language for spellchecking

-- Tabbing / Indentation
vim.opt.tabstop = 2 -- Tab width
vim.opt.shiftwidth = 2 -- Indent width
vim.opt.softtabstop = 2 -- Soft tab stop
vim.opt.expandtab = true -- Use spaces instead of tabs
vim.opt.smartindent = true -- Smart auto-indenting
vim.opt.autoindent = true -- Copy indent from current line

-- Folding (nvim-ufo provides the folds)
vim.opt.foldcolumn = "1"
vim.opt.signcolumn = "yes"

-- A file opened in a window left over from the dashboard, picker or file tree inherits its
-- window-local settings, so re-apply the gutter options whenever a normal file is shown
vim.api.nvim_create_autocmd("BufWinEnter", {
  group = vim.api.nvim_create_augroup("user_file_window_options", { clear = true }),
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" or vim.api.nvim_win_get_config(0).relative ~= "" then return end
    vim.wo.number = true
    vim.wo.relativenumber = true
    vim.wo.signcolumn = "yes"
    vim.wo.foldcolumn = "1"
  end,
})
