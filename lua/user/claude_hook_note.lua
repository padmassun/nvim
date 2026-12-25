-- Says at startup when Claude Code is installed, but the hooks of the review list (<Leader>al) are not
-- set up (claude/setup_claude.py adds them), or the folder that Neovim was started in is not recorded.

local hook_scripts = { "record_original.py", "record_shell_changes.py" }

local function claude_folder() return vim.env.CLAUDE_CONFIG_DIR or vim.fn.expand "~/.claude" end

local function review_folders_file() return claude_folder() .. "/review-folders" end

local function has_hooks()
  local config_folder = claude_folder()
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

-- Changes by shell commands are recorded in the folders of ~/.claude/review-folders, and in the folder
-- that Claude was started in
local function is_recorded(folder)
  local file = io.open(review_folders_file())
  if file then
    for line in file:lines() do
      line = vim.trim(line)
      local listed = line ~= "" and line:sub(1, 1) ~= "#" and vim.uv.fs_realpath(vim.fs.normalize(line))
      if listed and vim.fs.relpath(listed, folder) then
        file:close()
        return true
      end
    end
    file:close()
  end

  -- Claude keeps its conversations in a folder named after the folder that it was started in
  local home = vim.uv.fs_realpath(vim.uv.os_homedir())
  local parents = { folder }
  for parent in vim.fs.parents(folder) do
    table.insert(parents, parent)
  end
  for _, candidate in ipairs(parents) do
    if candidate == home then break end
    local name = candidate:gsub("[^%w]", "-")
    if #vim.fn.glob(("%s/projects/%s/*.jsonl"):format(claude_folder(), name), true, true) > 0 then return true end
  end
  return false
end

local function track_folder(folder)
  local file = io.open(review_folders_file(), "a+")
  if not file then
    vim.notify("Could not write " .. review_folders_file(), vim.log.levels.ERROR, { title = "Claude Code" })
    return
  end
  -- Start on a new line, also when the last one has no end
  local size = file:seek "end"
  local needs_line_end = size > 0 and file:seek("set", size - 1) and file:read(1) ~= "\n"
  file:write((needs_line_end and "\n" or "") .. vim.fn.fnamemodify(folder, ":~") .. "\n")
  file:close()
  vim.notify("Added to the recorded folders: " .. folder, vim.log.levels.INFO, { title = "Claude Code" })
end

local function note_unrecorded_folder()
  local folder = vim.uv.fs_realpath(vim.fn.getcwd())
  -- The home folder and "/" are too large to record, so there is nothing to suggest
  if not folder or folder == vim.uv.fs_realpath(vim.uv.os_homedir()) or folder == "/" then return end
  if is_recorded(folder) then return end
  vim.api.nvim_create_user_command(
    "ClaudeTrackFolder",
    function() track_folder(folder) end,
    { desc = "Record the changes that Claude makes in the folder Neovim was started in" }
  )
  vim.notify(
    ("Claude does not record this folder yet: %s\nTo record it: :ClaudeTrackFolder"):format(
      vim.fn.fnamemodify(folder, ":~")
    ),
    vim.log.levels.WARN,
    { title = "Claude Code", timeout = 8000 }
  )
end

vim.api.nvim_create_autocmd("User", {
  group = vim.api.nvim_create_augroup("user_claude_hook_note", { clear = true }),
  pattern = "VeryLazy", -- the notification window is ready then
  once = true,
  callback = function()
    if vim.fn.executable "claude" == 0 then return end
    if has_hooks() then
      note_unrecorded_folder()
      return
    end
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
