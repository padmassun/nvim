local keymap = vim.keymap.set

-- Buffers
keymap("n", "<A-,>", function() vim.cmd(vim.v.count1 .. "bprevious") end, { desc = "Previous buffer" })
keymap("n", "<A-.>", function() vim.cmd(vim.v.count1 .. "bnext") end, { desc = "Next buffer" })

-- Move between windows. Terminals get the same keys below.
keymap("n", "<C-h>", "<C-w>h", { desc = "Go to left window" })
keymap("n", "<C-j>", "<C-w>j", { desc = "Go to window below" })
keymap("n", "<C-k>", "<C-w>k", { desc = "Go to window above" })
keymap("n", "<C-l>", "<C-w>l", { desc = "Go to right window" })

-- Shift+Tab: the next window, round and round. Skips floating windows, such as messages. Not Ctrl+Tab, which
-- terminals send as Tab or use for their own tabs.
keymap("n", "<S-Tab>", function()
  local windows = vim.tbl_filter(
    function(window) return vim.api.nvim_win_get_config(window).relative == "" end,
    vim.api.nvim_tabpage_list_wins(0) -- in the order of the screen
  )
  local current = vim.fn.index(windows, vim.api.nvim_get_current_win()) -- from 0, and -1 in a floating window
  vim.api.nvim_set_current_win(windows[(current + 1) % #windows + 1])
end, { desc = "Go to next window" })

-- A letter on each other window, and the one you press takes you there
for _, keys in ipairs { "<Leader>w", "<C-w><Space>" } do
  keymap("n", keys, function() require "user.choose_window"() end, { desc = "Choose a window by letter" })
end

-- Save with Ctrl + s (stays in insert mode)
keymap("i", "<C-s>", "<C-o>:w<CR>", { desc = "Save file" })
keymap("n", "<C-s>", ":w<CR>", { desc = "Save file" })
keymap({ "x", "s" }, "<C-s>", "<Cmd>w<CR>", { desc = "Save file" }) -- keeps the selection

-- All three ask first when there are unsaved changes
keymap("n", "<Leader>c", function()
  if vim.bo.buftype == "" then
    require("snacks").bufdelete() -- keeps the window, and shows the file from before in it
  else
    vim.notify("There is no file here to close. <Leader>q closes the window.", vim.log.levels.WARN)
  end
end, { desc = "Close file" })
keymap("n", "<Leader>q", "<Cmd>confirm quit<CR>", { desc = "Close window" })
keymap("n", "<Leader>Q", "<Cmd>confirm quitall<CR>", { desc = "Quit Neovim" })

-- Extra cursors come from Neovim's Q. Its own key to remove them, Ctrl+L, goes to the right window here.
keymap("n", "<Esc>", function()
  vim.cmd.nohlsearch()
  vim.api.nvim_buf_clear_namespace(0, vim.api.nvim_create_namespace "nvim.multicursor", 0, -1)
  return "<Esc>"
end, { expr = true, desc = "Clear search highlights and extra cursors" })

-- Ctrl+click: go to the definition. Without this, Neovim places an extra cursor there.
keymap(
  { "n", "x" },
  "<C-LeftMouse>",
  "<LeftMouse><Cmd>lua require('user.language_servers').follow_click()<CR>",
  { desc = "Go to definition" }
)
keymap({ "n", "x" }, "<C-LeftDrag>", "<Nop>", { desc = "Nothing, part of Ctrl+click" })
keymap({ "n", "x" }, "<C-LeftRelease>", "<LeftRelease>", { desc = "End of Ctrl+click" })

-- Click on a name: show its documentation in a popup, like K
keymap(
  "n",
  "<LeftRelease>",
  "<LeftRelease><Cmd>lua require('user.language_servers').hover_click()<CR>",
  { desc = "Documentation of word" }
)

-- Move selected lines up/down
keymap("v", "<A-d>", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
keymap("v", "<A-e>", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })

-- Indent selected lines, and keep them selected to do it again
keymap("x", "<Tab>", ">gv", { desc = "Indent selection" })
keymap("x", "<S-Tab>", "<gv", { desc = "Unindent selection" })

-- Like ]d and [d, but only errors, not warnings
local function go_to_error(direction)
  return function() vim.diagnostic.jump { count = direction * vim.v.count1, severity = vim.diagnostic.severity.ERROR } end
end
keymap("n", "]e", go_to_error(1), { desc = "Next error" })
keymap("n", "[e", go_to_error(-1), { desc = "Previous error" })

-- Delete without overwriting the last yank, unless a register is named (e.g. "add).
-- With clipboard=unnamedplus, v:register is "+" when no register was typed.
local function without_yank(keys)
  return function()
    local no_register_typed = vim.v.register == "+" or vim.v.register == '"'
    return no_register_typed and '"_' .. keys or keys
  end
end

keymap({ "n", "v" }, "d", without_yank "d", { expr = true, desc = "Delete (no yank)" })
keymap("n", "dd", without_yank "dd", { expr = true, desc = "Delete line (no yank)" })
keymap({ "n", "v" }, "C", without_yank "C", { expr = true, desc = "Change to end of line (no yank)" })
keymap({ "n", "v" }, "D", without_yank "D", { expr = true, desc = "Delete to end of line (no yank)" })

-- The mappings above cannot tell a typed "+ from no register, so these keep it
for _, keys in ipairs { '"+d', '"+C', '"+D' } do
  keymap({ "n", "v" }, keys, keys, { desc = "Delete to clipboard" })
end
keymap("n", '"+dd', '"+dd', { desc = "Cut line to clipboard" })

-- Cut (x / X) goes to the system clipboard
keymap("n", "x", '"+x', { desc = "Cut character to clipboard" })
keymap("v", "x", '"+d', { desc = "Cut selection to clipboard" })
keymap("n", "X", '"+d', { desc = "Cut {motion} to clipboard" })
keymap("n", "XX", '"+dd', { desc = "Cut line to clipboard" })

-- Terminal
keymap("n", "<Leader>tt", "<Cmd>ToggleTerm<CR>", { desc = "Show / hide terminal" })
keymap("n", "<Leader>tc", "<Cmd>Cppath<CR>", { desc = "Copy command that runs this Python file" })
keymap("n", "<C-b>", function() require("user.run_python").run() end, { desc = "Run Python file in terminal" })

local terminal_keymaps_group = vim.api.nvim_create_augroup("user_terminal_keymaps", { clear = true })

-- Window movement in every terminal, but not in the floating windows of Claude and lazygit
vim.api.nvim_create_autocmd("TermOpen", {
  group = terminal_keymaps_group,
  pattern = "term://*",
  callback = function(event)
    -- These programs use the keys themselves, for example lazygit to move commits
    local is_floating = vim.api.nvim_win_get_config(0).relative ~= ""
    local command = event.match:match "//%d+:(.*)$" or ""
    local program = command:match '^"?(.-)"?%s+%-' or command -- may be a full path
    local name = vim.fn.fnamemodify(program, ":t:r")
    if is_floating and (name == "claude" or name == "lazygit") then return end
    keymap("t", "<C-h>", [[<Cmd>wincmd h<CR>]], { buffer = 0, desc = "Go to left window" })
    keymap("t", "<C-j>", [[<Cmd>wincmd j<CR>]], { buffer = 0, desc = "Go to window below" })
    keymap("t", "<C-k>", [[<Cmd>wincmd k<CR>]], { buffer = 0, desc = "Go to window above" })
    keymap("t", "<C-l>", [[<Cmd>wincmd l<CR>]], { buffer = 0, desc = "Go to right window" })
    keymap("t", "<C-w>", [[<C-\><C-n><C-w>]], { buffer = 0, remap = true, desc = "Window commands" })
  end,
})

-- <Esc>/jk leave terminal mode only in ToggleTerm, so TUIs like the Claude CLI still receive <Esc>.
-- A lazygit that you start in ToggleTerm needs <Esc> itself to go back.
vim.api.nvim_create_autocmd("TermOpen", {
  group = terminal_keymaps_group,
  pattern = "term://*toggleterm#*",
  callback = function(event)
    if event.match:find("lazygit", 1, true) then return end
    keymap("t", "<Esc>", [[<C-\><C-n>]], { buffer = 0, desc = "Leave terminal mode" })
    keymap("t", "jk", [[<C-\><C-n>]], { buffer = 0, desc = "Leave terminal mode" })
  end,
})
