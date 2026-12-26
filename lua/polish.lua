-- This will run last in the setup process.
require "user.options"
require "user.keybinds"
require "user.claude_hook_note"

-- Neovim only recognises a Django template by the {% tags %} near its top. Treat every HTML file in a
-- template folder as one, so that prettier never formats it.
vim.filetype.add {
  pattern = { [".*/templates?/.*%.html"] = { "htmldjango", { priority = 10 } } },
}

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
  -- Not :TermExec, which fails with a count until toggleterm has loaded. Its "dir" is not used either, because
  -- toggleterm does not quote it when it changes the folder of an open terminal.
  local change_folder = vim.o.shell:lower():find "cmd" and "cd /d " or "cd "
  local exec = require("toggleterm").exec
  local function run(command) exec(command, 2, 10, nil, "horizontal", "python") end
  run(change_folder .. vim.fn.shellescape(vim.fn.expand "%:p:h"))
  run(python_command .. " " .. vim.fn.shellescape(vim.fn.expand "%:p"))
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

-- `nvim .` or `nvim <folder>`: work as if plain `nvim` was started in that folder, so that the
-- auto-session-restore recipe restores its session. This has to happen before the folder is opened:
-- restoring over the file tree leaves only sidebars for a moment, and edgy.nvim then quits Neovim.
-- Without a saved session, the file tree opens as usual.
local function restore_session_of_folder_argument()
  local folder = vim.fn.argv(0)
  if vim.fn.argc() ~= 1 or vim.fn.isdirectory(folder) == 0 then return end
  folder = vim.fn.fnamemodify(folder, ":p"):gsub("([^:])[/\\]$", "%1") -- but keep "/" and "C:\"

  local session_file = require("resession.util").get_session_file(folder, "dirsession")
  if vim.fn.filereadable(session_file) == 0 then return end
  vim.cmd.cd(vim.fn.fnameescape(folder))
  vim.cmd "%argdelete"
end
restore_session_of_folder_argument()

-- Sessions also store 'cmdheight'. If it was larger when the session was saved, every start would
-- show empty rows below the status line, so always go back to the height from user/options.lua.
local command_line_height = vim.o.cmdheight
require("resession").add_hook("post_load", function() vim.o.cmdheight = command_line_height end)
