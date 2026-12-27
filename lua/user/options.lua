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
-- Python, after Enter in brackets: one level for the code, and the closing bracket below the start, as black does it
vim.g.python_indent = { open_paren = "shiftwidth()", closed_paren_align_last_line = false }

-- Clipboard: yank and paste use the system clipboard. The delete and cut keys in keybinds.lua rely on this.
vim.opt.clipboard = "unnamedplus"

-- Yanked text lights up for a moment. Color: YankedText in colors/brogrammer.lua
vim.api.nvim_create_autocmd("TextYankPost", {
  group = vim.api.nvim_create_augroup("user_highlight_yank", { clear = true }),
  callback = function() vim.hl.hl_op { higroup = "YankedText" } end,
})

-- Files
vim.opt.undofile = true -- Undo still works after closing and reopening a file
vim.opt.confirm = true -- Ask to save instead of refusing to quit
vim.opt.autoread = true -- Load files that changed on disk, such as Claude's edits

-- Neovim recognizes a Django template only by the {% tags %} near its top. Treat every HTML file in a template folder as
-- one, so that prettier never formats it.
vim.filetype.add {
  pattern = { [".*/templates?/.*%.html"] = { "htmldjango", { priority = 10 } } },
}

-- Search
vim.opt.ignorecase = true -- Ignore case...
vim.opt.smartcase = true -- ...unless the search has a capital letter

-- Windows
vim.opt.splitright = true -- New side by side windows open on the right
vim.opt.splitbelow = true -- New stacked windows open below
vim.opt.laststatus = 3 -- One status line for all windows
vim.opt.showmode = false -- The status line shows the mode
vim.opt.winborder = "rounded" -- Border of floating windows
vim.opt.fillchars = {
  eob = " ", -- No "~" below the end of a file
  foldopen = "", -- At the start of each fold. Color: FoldColumn in colors/brogrammer.lua
  foldclose = "",
  foldsep = " ",
  foldinner = " ", -- Instead of numbers for nested folds
  diff = "╱", -- In a diff, where the other side has more lines
}

-- Folding (nvim-ufo provides the folds). All folds start open. Set here and not when nvim-ufo loads: by then the windows
-- of a restored session exist already, and would keep their folds closed.
vim.opt.foldlevel = 99
vim.opt.foldlevelstart = 99
vim.opt.foldcolumn = "1"
vim.opt.signcolumn = "yes"

-- Left of the code: error (lua/user/diagnostics.lua), line number (%l), fold arrow (%C), Git bar and other signs (%s).
-- The error and the space after the number are only there with line numbers on, so that lists and terminals do not get
-- empty columns.
vim.opt.statuscolumn = "%{%v:lua.require'user.diagnostics'.icon()%}%=%l%{&number || &relativenumber ? ' ' : ''}%C%s"

-- A file opened in a window left over from the dashboard, picker or file tree inherits its
-- window-local settings, so re-apply the gutter options whenever a normal file is shown
vim.api.nvim_create_autocmd("BufWinEnter", {
  group = vim.api.nvim_create_augroup("user_file_window_options", { clear = true }),
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" or vim.api.nvim_win_get_config(0).relative ~= "" then return end
    vim.wo.number = true
    vim.wo.relativenumber = vim.go.relativenumber -- <Leader>un changes it
    vim.wo.signcolumn = "yes"
    vim.wo.foldcolumn = "1"
  end,
})

-- A diff folds the unchanged lines away. Start with these folds open; zM closes them and zR opens them again.
-- The Claude review sets its own folds after this.
local function open_diff_folds()
  for _, window in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.wo[window].diff then vim.wo[window][0].foldlevel = 99 end
  end
end
local diff_group = vim.api.nvim_create_augroup("user_diff_folds", { clear = true })
vim.api.nvim_create_autocmd("OptionSet", { group = diff_group, pattern = "diff", callback = open_diff_folds })
vim.api.nvim_create_autocmd("VimEnter", { group = diff_group, callback = open_diff_folds }) -- nvim -d
