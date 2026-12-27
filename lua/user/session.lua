-- What Neovim shows when it starts without a file: the files that were open in this folder the last time, or in a new
-- place an empty file with the file tree next to it. Set up by lua/plugins/session.lua.

local M = {}

-- Not "dirsession", which the AstroNvim config on the `astrovim` branch uses
local SESSIONS = "dirsession-own"

local folder -- whose session this Neovim restores and saves; nil when it was started with a file

local function is_saved_file(bufnr)
  return vim.bo[bufnr].buftype == ""
    and vim.bo[bufnr].buflisted
    and not vim.tbl_contains({ "gitcommit", "gitrebase" }, vim.bo[bufnr].filetype)
    and vim.fn.filereadable(vim.api.nvim_buf_get_name(bufnr)) == 1
end
M.is_saved_file = is_saved_file

local function saved_files() return vim.tbl_filter(is_saved_file, vim.api.nvim_list_bufs()) end

-- `nvim .` and `nvim <folder>` work like `nvim` in that folder. Before Neovim opens the folder itself.
function M.enter_folder_argument()
  local argument = vim.fn.argv(0)
  if vim.fn.argc() ~= 1 or vim.fn.isdirectory(argument) == 0 then return end
  vim.cmd.cd(vim.fn.fnameescape(argument))
  vim.cmd "%argdelete"
  vim.cmd "silent! 0file" -- the first buffer has the name of the folder already
end

---------------------------------------------------------------- start

-- The file that you used last, in a window that shows none
local function show_last_file()
  if is_saved_file(vim.api.nvim_get_current_buf()) then return end
  local last = require("user.file_list").open_files()[1]
  if last then vim.api.nvim_set_current_buf(last.bufnr) end
end

local function restore()
  local resession = require "resession"
  local session_file = require("resession.util").get_session_file(folder, SESSIONS)
  if vim.fn.filereadable(session_file) == 0 then return false end
  local ok, reason = pcall(resession.load, folder, { dir = SESSIONS, silence_errors = true })
  if not ok then
    vim.notify("The session of this folder could not be restored:\n" .. reason, vim.log.levels.WARN)
    return false
  end
  vim.cmd.cd(vim.fn.fnameescape(folder))

  -- Files that were deleted or renamed since then
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(bufnr)
    if vim.bo[bufnr].buflisted and name ~= "" and vim.fn.filereadable(name) == 0 then
      require("snacks").bufdelete { buf = bufnr, force = true }
    end
  end
  show_last_file()
  return #saved_files() > 0
end

-- The empty file goes away when you open another one, unless you typed something in it
local function show_new_place()
  local empty = vim.api.nvim_get_current_buf()
  vim.cmd "Neotree focus" -- the cursor starts in the tree
  vim.api.nvim_create_autocmd("BufEnter", {
    group = vim.api.nvim_create_augroup("user_empty_file", { clear = true }),
    callback = vim.schedule_wrap(function()
      if not vim.api.nvim_buf_is_valid(empty) or vim.api.nvim_buf_get_name(empty) ~= "" then
        pcall(vim.api.nvim_del_augroup_by_name, "user_empty_file")
      elseif #vim.fn.win_findbuf(empty) == 0 and not vim.bo[empty].modified then
        vim.api.nvim_buf_delete(empty, {})
      end
    end),
  })
end

---------------------------------------------------------------- end

-- Only windows with files may be left: a closed neighbor cannot leave an empty pane or its width behind. The tab page
-- of a Claude review goes too.
local function close_other_windows()
  local was_in_file = is_saved_file(vim.api.nvim_get_current_buf())
  local last = require("user.file_list").open_files()[1]
  for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
    local has_file = false
    for _, window in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      if is_saved_file(vim.api.nvim_win_get_buf(window)) then has_file = true end
    end
    if vim.t[tab].claude_review and #vim.api.nvim_list_tabpages() > 1 then has_file = false end
    for _, window in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
      local is_kept = has_file and is_saved_file(vim.api.nvim_win_get_buf(window))
      if not is_kept then pcall(vim.api.nvim_win_close, window, true) end -- fails for the very last window
    end
  end
  -- From the tree or a terminal, go to the file that was used last, so that the cursor is there after the restart
  if last and not was_in_file then
    local window = vim.fn.win_findbuf(last.bufnr)[1]
    if window then vim.api.nvim_set_current_win(window) end
  end
end

local function save()
  if not folder then return end
  local resession = require "resession"
  if #saved_files() == 0 then
    local session_file = require("resession.util").get_session_file(folder, SESSIONS)
    if vim.fn.filereadable(session_file) == 1 then resession.delete(folder, { dir = SESSIONS }) end
    return
  end
  vim.o.eventignore = "all" -- plugins should not react to closing these windows
  close_other_windows()
  vim.o.eventignore = ""
  resession.save(folder, { dir = SESSIONS, notify = false })
end

-- Whether the files of this Neovim come back at the next start. Not when it was started with a file.
function M.is_saved() return folder ~= nil end

---------------------------------------------------------------- setup

function M.setup()
  local group = vim.api.nvim_create_augroup("user_session", { clear = true })
  local reads_pipe = false
  vim.api.nvim_create_autocmd("StdinReadPre", { group = group, callback = function() reads_pipe = true end })

  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    nested = true, -- so that the restored files get their colors
    callback = function()
      local is_empty = vim.api.nvim_buf_get_name(0) == ""
        and vim.api.nvim_buf_line_count(0) == 1
        and vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] == ""
      if vim.fn.argc() > 0 or reads_pipe or not is_empty or #vim.api.nvim_list_uis() == 0 then return end
      folder = vim.fn.getcwd()
      if not restore() then show_new_place() end
    end,
  })
  vim.api.nvim_create_autocmd("VimLeavePre", { group = group, callback = save })
end

return M
