-- Claude Code inside Neovim, and the review of its changes. The code is in lua/user/claude_*.lua.

local toggle_key = "<C-g>"

local shared = require "user.claude_shared"

-- The first open after Neovim starts continues the last conversation of the folder. A running Claude is
-- only shown again, and after it exits, the next open starts a new conversation.
local opened_before = false
local function open_claude()
  local is_running = require("claudecode.terminal").get_active_terminal_bufnr() ~= nil
  local continue = not opened_before and not is_running and shared.has_conversation(vim.fn.getcwd())
  opened_before = true
  vim.cmd(continue and "ClaudeCodeOpen --continue" or "ClaudeCodeOpen")
end

-- Show the Claude of this Neovim, without adding text to its prompt. Claude already sees what is selected in Neovim, and
-- <Leader>as adds a selection to the prompt as an @mention.
local function show_claude()
  require("user.claude_window").close_in_other_tabs()
  open_claude()
end

-- Ctrl+G: in tmux the Claude that all Neovims share, elsewhere the one of this Neovim
local function show_main_claude()
  if shared.is_available() then
    shared.show()
  else
    show_claude()
  end
end

-- Adds text to the prompt of this Neovim's Claude when it runs, else to that of the main one
local function send_to_claude(text)
  local terminal = require "claudecode.terminal"
  local is_running = terminal.get_active_terminal_bufnr() ~= nil
  if not is_running and shared.is_available() then
    shared.send(text)
    return
  end
  local function send() terminal.send_to_terminal(text, { submit = false }) end
  show_claude()
  if is_running then
    send()
    return
  end
  shared.when_ready(function()
    local bufnr = terminal.get_active_terminal_bufnr()
    return bufnr and table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
  end, send)
end

-- <Leader>as: the change or line under the cursor, or the selected lines, as an @mention. In the file tree the
-- file under the cursor.
local function send_reference()
  if vim.bo.filetype == "neo-tree" and vim.fn.mode() == "n" then
    vim.cmd.ClaudeCodeTreeAdd()
    return
  end
  local first, last
  if vim.fn.mode():find "^[vV\22]" then
    if vim.bo.filetype == "neo-tree" then -- there the selected lines are files
      vim.cmd.ClaudeCodeSend()
      return
    end
    first, last = vim.fn.line "v", vim.fn.line "."
    if first > last then
      first, last = last, first
    end
    vim.cmd.normal { vim.keycode "<Esc>", bang = true }
  end
  local reference = require("user.claude_diff_view").reference(first, last)
  if not reference then
    vim.notify("There is no file here to send", vim.log.levels.WARN, { title = "Claude Code" })
    return
  end
  local mention = ("%s#L%d"):format(reference.path, reference.first)
  if reference.last > reference.first then mention = mention .. "-" .. reference.last end
  local text = mention:find "%s" and ('@"%s" '):format(mention) or ("@%s "):format(mention)
  if reference.removed and #reference.removed > 0 then
    text = text .. "\nThe old text there:\n" .. table.concat(reference.removed, "\n") .. "\n"
  end
  send_to_claude(text)
end

-- For keys: loads the review code when the key is pressed
local function review(name)
  return function() require("user.claude_review")[name]() end
end
local function plan_changes(name)
  return function() require("user.plan_changes")[name]() end
end
local function diff_view(name)
  return function() require("user.claude_diff_view")[name]() end
end

---@type LazySpec
return {
  "coder/claudecode.nvim",
  dependencies = { "folke/snacks.nvim" },
  -- Load at startup so Neovim is always registered as an IDE, also for a `claude` started in
  -- another terminal (connect that one with /ide)
  event = "VeryLazy",
  init = function()
    require "user.claude_hook_note"
    require("user.claude_review").setup_proposals()
    require("user.claude_window").setup()
  end,
  keys = {
    { toggle_key, show_main_claude, mode = { "n", "i", "x" }, desc = "Show Claude" },
    { "<Leader>aG", show_claude, desc = "Show Claude for this folder" },
    { "<Leader>ar", "<Cmd>ClaudeCode --resume<CR>", desc = "Resume an older conversation" },
    { "<Leader>am", "<Cmd>ClaudeCodeSelectModel<CR>", desc = "Choose model" },
    { "<Leader>as", send_reference, mode = { "n", "x" }, desc = "Send change, line or selection" },
    { "<Leader>ab", "<Cmd>ClaudeCodeAdd %<CR>", desc = "Add current file" },

    -- Reviewing. Lowercase for the current file, capital for all. They answer the edits that Claude
    -- proposes, or else work on the changes in the review list.
    { "<Leader>al", review "show_changes", desc = "List Claude's changes" },
    { "<Leader>aL", review "choose_session", desc = "List changes of a session" },
    { "<Leader>aa", review "accept_current", desc = "Accept current file" },
    { "<Leader>aA", review "accept_all", desc = "Accept all changes" },
    { "<Leader>ad", review "deny_current", desc = "Deny current file" },
    { "<Leader>aD", review "deny_all", desc = "Deny all changes" },
    { "<Leader>ay", diff_view "accept_change", desc = "Accept this change" },
    { "<Leader>an", diff_view "reject_change", desc = "Deny this change" },
    { "<Leader>at", diff_view "toggle_layout", desc = "Side by side / line by line" },
    { "<Leader>au", review "undo", desc = "Undo last answer" },
    { "<Leader>ah", review "show_history", desc = "History of your answers" },
    { "<Leader>ag", review "toggle_git", desc = "Include Git changes on / off" },
    { "<Leader>ap", plan_changes "show", desc = "Plan: changes since the last answer" },
    { "<Leader>aP", plan_changes "choose", desc = "Plan: choose another one" },
  },
  opts = {
    -- Edits files without asking. The changes are reviewed afterwards with <Leader>al.
    terminal_cmd = "claude --permission-mode acceptEdits",
    env = { CLAUDE_NVIM_STATUS_FILE = require("user.claude_status").file },
    terminal = {
      provider = "snacks", -- the floating window options below only work with snacks
      snacks_win_opts = {
        position = "float",
        width = function() return math.min(vim.o.columns, math.max(80, vim.o.columns - 20)) end,
        height = function() return math.min(vim.o.lines, math.max(20, vim.o.lines - 10)) end,
        border = "single",
        backdrop = false,
        keys = {
          claude_hide = { toggle_key, function(self) self:hide() end, mode = { "n", "t" }, desc = "Hide Claude" },
        },
      },
    },
  },
}
