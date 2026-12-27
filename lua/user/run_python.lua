-- Runs the current Python file: in a terminal, or with a command to paste elsewhere.
-- The keys are in keybinds.lua.

local M = {}

local python_command = vim.uv.os_uname().sysname == "Linux" and "python3" or "python"

local function current_file_runnable_message()
  if vim.bo.buftype ~= "" then return "Can't run python file on terminal" end
  if vim.fn.expand "%" == "" then return "Can't run python on unnamed file" end
  return nil
end

-- Save and run the current Python file in ToggleTerm #2 (bottom split)
function M.run()
  local error_message = current_file_runnable_message()
  if error_message ~= nil then
    vim.notify(error_message, vim.log.levels.WARN, { title = "toggleterm" })
    return
  end
  if vim.bo.filetype ~= "python" then
    vim.notify("Not a Python buffer.", vim.log.levels.WARN, { title = "toggleterm" })
    return
  end

  vim.cmd "write"
  -- Not :TermExec, which fails with a count until toggleterm has loaded. Its "dir" is not used either, because
  -- toggleterm does not quote it when it changes the folder of an open terminal.
  local change_folder = vim.o.shell:lower():find "cmd" and "cd /d " or "cd "
  local exec = require("toggleterm").exec
  local function run(command) exec(command, 2, 10, nil, "horizontal", "python") end
  run(change_folder .. vim.fn.shellescape(vim.fn.expand "%:p:h"))
  run(python_command .. " " .. vim.fn.shellescape(vim.fn.expand "%:p"))
end

-- Copy a shell command that runs the current Python file to the clipboard
vim.api.nvim_create_user_command("Cppath", function()
  local error_message = current_file_runnable_message()
  if error_message ~= nil then
    vim.notify(error_message, vim.log.levels.WARN, { title = "Cppath" })
    return
  end

  vim.cmd "write"
  local command = ('cd "%s" && %s "%s"'):format(vim.fn.expand "%:p:h", python_command, vim.fn.expand "%:p")
  vim.fn.setreg("+", command)
  vim.notify('Copied "' .. command .. '" to the clipboard!')
end, { desc = "Copy 'cd && python <file>' command to clipboard" })

return M
