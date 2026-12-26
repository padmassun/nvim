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

-- Clipboard: yank and paste use the system clipboard. The delete and cut keys in keybinds.lua rely on this.
vim.opt.clipboard = "unnamedplus"

-- Files
vim.opt.undofile = true -- Undo still works after closing and reopening a file
vim.opt.confirm = true -- Ask to save instead of refusing to quit
vim.opt.autoread = true -- Load files that changed on disk, such as Claude's edits

-- Search
vim.opt.ignorecase = true -- Ignore case...
vim.opt.smartcase = true -- ...unless the search has a capital letter

-- Windows
vim.opt.splitright = true -- New side by side windows open on the right
vim.opt.splitbelow = true -- New stacked windows open below
vim.opt.laststatus = 3 -- One status line for all windows
vim.opt.winborder = "rounded" -- Border of floating windows
vim.opt.fillchars = { eob = " " } -- No "~" below the end of a file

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
