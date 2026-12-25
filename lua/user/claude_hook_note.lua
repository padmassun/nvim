-- Says at startup when Claude Code is installed, but the hooks of the review list (<Leader>al) are not
-- set up. claude/setup_claude.py adds them.

local hook_scripts = { "record_original.py", "record_shell_changes.py" }

local function has_hooks()
  local config_folder = vim.env.CLAUDE_CONFIG_DIR or vim.fn.expand "~/.claude"
  local file = io.open(config_folder .. "/settings.json")
  if not file then return false end
  local is_json, settings = pcall(vim.json.decode, file:read "*a")
  file:close()
  if not is_json or type(settings) ~= "table" or type(settings.hooks) ~= "table" then return false end
  -- On Windows the path of a script is in "args", elsewhere in "command"
  local hooks = vim.inspect(settings.hooks)
  for _, script in ipairs(hook_scripts) do
    if not hooks:find(script, 1, true) then return false end
  end
  return true
end

-- A small window with only the command, so that it can be copied like any text. It floats, so that the
-- dashboard cannot hide it.
local function show_command(command)
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.bo[buffer].bufhidden = "wipe"
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, { command })
  local width = math.min(vim.o.columns - 4, math.max(vim.fn.strdisplaywidth(command) + 2, 40))
  local window = vim.api.nvim_open_win(buffer, true, {
    relative = "editor",
    row = math.floor(vim.o.lines / 2) - 2,
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = 1,
    style = "minimal",
    border = "rounded",
    title = " yy copies, q closes ",
    zindex = 60,
  })
  vim.wo[window].wrap = true
  vim.api.nvim_win_set_height(window, math.ceil(vim.fn.strdisplaywidth(command) / width))
  vim.keymap.set("n", "q", "<cmd>close<cr>", { buffer = buffer, nowait = true, desc = "Close" })
end

vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("user_claude_hook_note", { clear = true }),
  pattern = "VeryLazy", -- the notification window is ready then
  once = true,
  callback = function()
    if vim.fn.executable "claude" == 0 or has_hooks() then return end
    local script = vim.fn.stdpath "config" .. "/claude/setup_claude.py"
    local python = vim.fn.has "win32" == 1 and "python" or "python3"
    local command = ('%s "%s"'):format(python, script)
    vim.api.nvim_create_user_command(
      "ClaudeSetupCommand",
      function() show_command(command) end,
      { desc = "Show the command that sets up the Claude review list" }
    )
    vim.notify(
      "The review list (<Leader>al) is not set up. Run:\n" .. command .. "\nTo copy it: :ClaudeSetupCommand",
      vim.log.levels.WARN,
      { title = "Claude Code", timeout = 8000 }
    )
  end,
})
