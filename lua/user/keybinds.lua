local keymap = vim.keymap.set

-- Buffers
keymap("n", "<A-,>", function() require("astrocore.buffer").nav(-vim.v.count1) end, { desc = "Previous buffer" })
keymap("n", "<A-.>", function() require("astrocore.buffer").nav(vim.v.count1) end, { desc = "Next buffer" })

-- Save with Ctrl + s (stays in insert mode)
keymap("i", "<C-s>", "<C-o>:w<CR>", { desc = "Save file" })
keymap("n", "<C-s>", ":w<CR>", { desc = "Save file" })

-- Move selected lines up/down
keymap("v", "<A-d>", ":m '>+1<CR>gv=gv", { desc = "Move selection down" })
keymap("v", "<A-e>", ":m '<-2<CR>gv=gv", { desc = "Move selection up" })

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
keymap("n", "<leader>tt", "<cmd>ToggleTerm<CR>", { desc = "Toggle terminal" })
keymap("n", "<leader>tc", "<cmd>Cppath<CR>", { desc = "Copy 'cd && python <file>' command" })

local terminal_keymaps_group = vim.api.nvim_create_augroup("user_terminal_keymaps", { clear = true })

-- Window movement in every terminal, including the Claude Code split
vim.api.nvim_create_autocmd("TermOpen", {
  group = terminal_keymaps_group,
  pattern = "term://*",
  callback = function(event)
    -- Not in the floating Claude window, so Claude Code receives these keys itself
    local is_floating = vim.api.nvim_win_get_config(0).relative ~= ""
    local command = event.match:match "//%d+:(.*)$" or ""
    local program = command:match '^"?(.-)"?%s+%-' or command -- may be a full path
    if is_floating and vim.fn.fnamemodify(program, ":t:r") == "claude" then return end
    local buffer_opts = { buffer = 0 }
    keymap("t", "<C-h>", [[<Cmd>wincmd h<CR>]], buffer_opts)
    keymap("t", "<C-j>", [[<Cmd>wincmd j<CR>]], buffer_opts)
    keymap("t", "<C-k>", [[<Cmd>wincmd k<CR>]], buffer_opts)
    keymap("t", "<C-l>", [[<Cmd>wincmd l<CR>]], buffer_opts)
    keymap("t", "<C-w>", [[<C-\><C-n><C-w>]], buffer_opts)
  end,
})

-- <Esc>/jk leave terminal mode only in ToggleTerm, so TUIs like the Claude CLI still receive <Esc>.
-- Lazygit also runs in ToggleTerm, but needs <Esc> itself to go back.
vim.api.nvim_create_autocmd("TermOpen", {
  group = terminal_keymaps_group,
  pattern = "term://*toggleterm#*",
  callback = function(event)
    if event.match:find("lazygit", 1, true) then return end
    local buffer_opts = { buffer = 0 }
    keymap("t", "<Esc>", [[<C-\><C-n>]], buffer_opts)
    keymap("t", "jk", [[<C-\><C-n>]], buffer_opts)
  end,
})

-- Space o: switch between the file tree and the file. AstroNvim goes back with `wincmd p`, but
-- edgy.nvim opens more tree panels when the tree gets focus, so the previous window is often
-- another panel. Remember the file window instead.
local window_before_tree

local function is_file_window(window)
  if not window or not vim.api.nvim_win_is_valid(window) then return false end
  if vim.api.nvim_win_get_tabpage(window) ~= vim.api.nvim_get_current_tabpage() then return false end
  local buffer = vim.api.nvim_win_get_buf(window)
  return vim.bo[buffer].buftype == "" and vim.api.nvim_win_get_config(window).relative == ""
end

keymap("n", "<Leader>o", function()
  if vim.bo.filetype ~= "neo-tree" then
    window_before_tree = vim.api.nvim_get_current_win()
    vim.cmd.Neotree "focus"
    return
  end
  local windows = { window_before_tree }
  vim.list_extend(windows, vim.api.nvim_tabpage_list_wins(0))
  for _, window in pairs(windows) do
    if is_file_window(window) then return vim.api.nvim_set_current_win(window) end
  end
end, { desc = "Toggle Explorer Focus" })
