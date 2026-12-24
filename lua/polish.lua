-- This will run last in the setup process.
require "user.options"
require "user.keybinds"

local function current_file_runnable_message()
  if vim.bo.buftype ~= "" then return "Can't run python file on terminal" end
  if vim.fn.expand "%" == "" then return "Can't run python on unnamed file" end
  return nil
end

-- Save and run the current Python file in ToggleTerm #2 (bottom split)
vim.keymap.set("n", "<C-b>", function()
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
  local python_command = vim.uv.os_uname().sysname == "Linux" and "python3" or "python"
  vim.cmd(
    ('2TermExec size=10 direction=horizontal name=python dir="%s" cmd="%s %s"'):format(
      vim.fn.expand "%:p:h",
      python_command,
      vim.fn.expand "%:p"
    )
  )
end, { desc = "Run Python file in terminal" })

-- Copy a shell command that runs the current Python file to the clipboard
vim.api.nvim_create_user_command("Cppath", function()
  local error_message = current_file_runnable_message()
  if error_message ~= nil then
    vim.notify(error_message, vim.log.levels.WARN, { title = "Cppath" })
    return
  end

  vim.cmd "write"
  local command = ('cd "%s" && python "%s"'):format(vim.fn.expand "%:p:h", vim.fn.expand "%:p")
  vim.fn.setreg("+", command)
  vim.notify('Copied "' .. command .. '" to the clipboard!')
end, { desc = "Copy 'cd && python <file>' command to clipboard" })
