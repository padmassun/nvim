-- One Claude for all Neovims in tmux. It runs in a tmux session of its own, so it goes on when Neovim quits,
-- and Ctrl+G shows it in a popup. terminal/tmux.conf makes Ctrl+G close the popup again.
--
-- Without tmux, for example on Windows, lua/plugins/claude.lua uses the Claude inside Neovim instead.

local M = {}

local SESSION = "claude-main"

local has_checked_key = false

local function notify(message, level) vim.notify(message, level or vim.log.levels.INFO, { title = "Claude Code" }) end

-- Returns the output, or nil and the reason
local function tmux(arguments, input)
  local result = vim.system(vim.list_extend({ "tmux" }, arguments), { stdin = input, text = true }):wait()
  if result.code ~= 0 then return nil, vim.trim(result.stderr or "") end
  return result.stdout or ""
end

function M.is_available() return vim.env.TMUX ~= nil and vim.fn.executable "tmux" == 1 end

-- Claude keeps the conversations of a folder under its config folder, in a folder named after the path
function M.has_conversation(folder)
  local config_folder = vim.env.CLAUDE_CONFIG_DIR or vim.fn.expand "~/.claude"
  local project = folder:gsub("[^%w]", "-")
  return #vim.fn.glob(("%s/projects/%s/*.jsonl"):format(config_folder, project), true, true) > 0
end

-- The folder of all projects when the current repository is in one, else the repository itself
local function start_folder()
  local current = vim.uv.fs_realpath(vim.fn.getcwd())
  local repo = vim.fs.root(current, ".git")
  if not repo then return current end
  local parent = vim.fs.dirname(repo)
  if parent == vim.uv.fs_realpath(vim.uv.os_homedir()) then return repo end
  for name in vim.fs.dir(parent) do
    local folder = vim.fs.joinpath(parent, name)
    if folder ~= repo and vim.uv.fs_stat(folder .. "/.git") then return parent end
  end
  return repo
end

-- Returns "running", "started", or nil when it could not start
local function start()
  if tmux { "has-session", "-t", "=" .. SESSION } then return "running" end
  local claude = vim.fn.exepath "claude"
  if claude == "" then
    notify("Claude Code is not installed", vim.log.levels.ERROR)
    return nil
  end
  local folder = start_folder()
  local arguments = { "new-session", "-d", "-s", SESSION, "-c", folder }
  -- The session gets the environment of the tmux server, not that of Neovim
  vim.list_extend(arguments, { "-e", "CLAUDE_NVIM_STATUS_FILE=" .. require("user.claude_status").shared_file })
  if vim.env.CLAUDE_CONFIG_DIR then
    vim.list_extend(arguments, { "-e", "CLAUDE_CONFIG_DIR=" .. vim.env.CLAUDE_CONFIG_DIR })
  end
  vim.list_extend(arguments, { "--", claude, "--permission-mode", "acceptEdits" })
  if M.has_conversation(folder) then table.insert(arguments, "--continue") end
  local ok, reason = tmux(arguments)
  if not ok then
    notify("Could not start Claude in tmux: " .. reason, vim.log.levels.ERROR)
    return nil
  end
  return "started"
end

local function warn_without_key()
  if has_checked_key then return end
  has_checked_key = true
  local keys = tmux { "list-keys", "-T", "root" }
  if keys and not keys:find(SESSION, 1, true) then
    notify(
      "Ctrl+G does not close the popup yet. Make this the first line of ~/.tmux.conf and load it again:\n"
        .. ("source-file -q %s/terminal/tmux.conf"):format(vim.fn.fnamemodify(vim.fn.stdpath "config", ":~")),
      vim.log.levels.WARN
    )
  end
end

-- While a popup is open, tmux ignores the mouse outside it, so also on the bar with the tabs (tmux windows). So the popup
-- gets a bar of its own that shows the tabs behind it. terminal/tmux.conf has the mouse keys for it.
-- Returns the session behind the popup, or nil when there is none.
local function show_tabs_in_popup()
  local session = tmux { "display-message", "-p", "-t", vim.env.TMUX_PANE, "#{session_name}" }
  session = session and vim.trim(session)
  if not session or session == "" or session == SESSION then
    tmux { "set-option", "-t", SESSION, "status", "off" }
    return nil
  end
  local function tab(style)
    return "#[range=user|#{window_index}" .. style .. "] #{window_index}:#{window_name}#{window_flags} #[norange]"
  end
  -- #{S:} goes through all sessions, #{W:} through the tabs of one, with a second text for the current tab
  local tabs = "#{W:" .. tab "" .. "," .. "#[list=focus]" .. tab "#,reverse" .. "#[noreverse]#[list=on]}"
  local bar = ("#[align=left]#[list=on]#[list=left-marker]<#[list=right-marker]>#[list=on]#{S:#{?#{==:#{session_name},%s},%s,}}#[nolist]"):format(
    session,
    tabs
  )
  tmux { "set-option", "-t", SESSION, "@popup_from", session }
  tmux { "set-option", "-t", SESSION, "status-format[0]", bar }
  tmux { "set-option", "-t", SESSION, "status", "on" }
  return session
end

local function open_popup()
  warn_without_key()
  local session = show_tabs_in_popup()
  local socket = vim.env.TMUX:match "^[^,]+"
  -- Without $TMUX, because tmux does not start inside itself otherwise
  local attach = ("env -u TMUX tmux -S %s attach-session -t %s"):format(
    vim.fn.shellescape(socket),
    vim.fn.shellescape("=" .. SESSION)
  )
  if session then
    -- Hides the bar behind the popup, so that there are not two. "-u" gives it back when the popup closes.
    local set_bar = ("tmux -S %s set-option -t %s"):format(
      vim.fn.shellescape(socket),
      vim.fn.shellescape("=" .. session .. ":")
    )
    attach = ('trap "%s -u status" EXIT; %s status off; %s'):format(set_bar, set_bar, attach)
  end
  local command = { "tmux", "display-popup", "-E", "-w", "90%", "-h", "90%", attach }
  -- Runs until the popup closes. Neovim does not wait for it.
  vim.system(command, { text = true }, function(result)
    vim.schedule(function()
      vim.cmd.checktime() -- loads the files that Claude changed
      local reason = vim.trim(result.stderr or "")
      if result.code ~= 0 and reason ~= "" then
        notify("tmux could not show Claude: " .. reason, vim.log.levels.ERROR)
      end
    end)
  end)
end

function M.show()
  if start() then open_popup() end
end

-- Runs callback when a new Claude has drawn its prompt, because it loses text that comes earlier. read()
-- returns what is on its screen.
function M.when_ready(read, callback)
  local previous, same_count, tries = "", 0, 0
  local function look()
    local screen = vim.trim(read() or "")
    same_count = screen ~= "" and screen == previous and same_count + 1 or 0
    previous, tries = screen, tries + 1
    if same_count == 3 then
      callback()
    elseif tries < 60 then
      vim.defer_fn(look, 300)
    else
      notify("Claude did not get ready, so nothing was sent", vim.log.levels.WARN)
    end
  end
  look()
end

-- Adds text to the prompt without submitting it, and shows Claude
function M.send(text)
  local state = start()
  if not state then return end
  local pane = "=" .. SESSION .. ":"
  local function paste()
    local ok, reason = tmux({ "load-buffer", "-b", "nvim-to-claude", "-" }, text)
    if ok then
      -- -p: marked as pasted, and -r: with its line breaks. So nothing in it is taken for Enter.
      ok, reason = tmux { "paste-buffer", "-p", "-r", "-d", "-b", "nvim-to-claude", "-t", pane }
    end
    if not ok then notify("Could not send this to Claude: " .. reason, vim.log.levels.ERROR) end
  end
  if state == "running" then
    paste()
  else
    M.when_ready(function() return tmux { "capture-pane", "-p", "-t", pane } end, paste)
  end
  open_popup()
end

return M
