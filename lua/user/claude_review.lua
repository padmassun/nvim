-- Review the files that Claude changed in a session, with or without git.
--
-- The Claude Code hook claude/record_original.py keeps a copy of each file before Claude first
-- edits it. This module compares those copies with the files on disk. "Keep" and "restore" both
-- delete the copy, so the next edit by Claude starts a new comparison.
--
-- Files that Claude only changed through shell commands are not recorded.

local M = {}

local cache_folder = (vim.env.XDG_CACHE_HOME or vim.fn.expand "~/.cache") .. "/claude-changes"
local diff_view = require "user.claude_diff_view"
local text_diff = vim.text and vim.text.diff or vim.diff

local close_diff_tab, show_session -- defined below

local function notify(message, level) vim.notify(message, level or vim.log.levels.INFO, { title = "Claude changes" }) end

-- Title bars above the two sides of a diff. "%" is a special character there, so it is doubled.
local function set_diff_titles(before_window, after_window, path, after_text)
  local name = vim.fn.fnamemodify(path, ":t"):gsub("%%", "%%%%")
  local function set_title(window, title)
    if not window or not vim.api.nvim_win_is_valid(window) then return end
    vim.w[window].claude_diff_title = { text = title, buffer = vim.api.nvim_win_get_buf(window) }
    vim.wo[window].winbar = title
  end
  set_title(before_window, "%#DiagnosticError#%= BEFORE: " .. name .. " %=%*")
  set_title(after_window, "%#DiagnosticOk#%= AFTER: " .. name .. "  (" .. after_text .. ") %=%*")
end

-- AstroNvim puts its own title bar back whenever a file finishes loading
local function put_diff_titles_back()
  for _, window in ipairs(vim.api.nvim_list_wins()) do
    local title = vim.w[window].claude_diff_title
    if title and title.buffer == vim.api.nvim_win_get_buf(window) then vim.wo[window].winbar = title.text end
  end
end

-- Returns the content of a file, or nil when it does not exist
local function read_file(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local content = file:read "*a"
  file:close()
  return content
end

local function read_json(path)
  local ok, data = pcall(vim.json.decode, read_file(path) or "")
  return ok and data or nil
end

-- The files of a session that differ from their original
-- session: { records_folder, only_files_in }, where only_files_in is optional
local function changed_files(session)
  local changes = {}
  for _, record_file in ipairs(vim.fn.glob(session.records_folder .. "/*.json", true, true)) do
    local record = read_json(record_file)
    local is_wanted = record
      and record.path
      and (not session.only_files_in or vim.fs.relpath(session.only_files_in, record.path))
    if is_wanted then
      local original_file = record_file:gsub("%.json$", ".orig")
      local original = record.existed and read_file(original_file) or nil
      local current = read_file(record.path)
      -- Without its copy, an existing file would look new, and restoring it would delete it
      local copy_is_missing = record.existed and original == nil
      if original ~= current and not copy_is_missing then
        table.insert(changes, {
          path = record.path,
          original = original,
          current = current,
          status = original == nil and "new" or current == nil and "deleted" or "changed",
          record_file = record_file,
          original_file = original_file,
        })
      end
    end
  end
  table.sort(changes, function(first, second) return first.path < second.path end)
  return changes
end

-- All sessions with changes, newest first. With `folder`, only those started in that folder.
-- Sessions with changes, the newest first. With a folder: only sessions that were started in it, in
-- a folder above it or in a folder below it. From a folder above, only the files in "folder" count.
local function sessions_with_changes(folder)
  local sessions = {}
  for _, session_file in ipairs(vim.fn.glob(cache_folder .. "/*/session.json", true, true)) do
    local info = read_json(session_file)
    local started_above = info and folder and info.folder ~= folder and vim.fs.relpath(info.folder, folder) ~= nil
    if info and (not folder or started_above or vim.fs.relpath(folder, info.folder)) then
      local records_folder = vim.fs.dirname(session_file)
      local session = { records_folder = records_folder, only_files_in = started_above and folder or nil }
      local changes = changed_files(session)
      if #changes > 0 then
        local status = vim.uv.fs_stat(records_folder)
        table.insert(sessions, {
          session = session,
          folder = info.folder,
          time = status and status.mtime.sec or 0,
          file_count = #changes,
        })
      end
    end
  end
  table.sort(sessions, function(first, second) return first.time > second.time end)
  return sessions
end

local function forget(change)
  os.remove(change.record_file)
  os.remove(change.original_file)
end

-- The buffer that shows a file, or nil. (bufnr() would treat the path as a pattern.)
local function buffer_of(path)
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.uv.fs_realpath(vim.api.nvim_buf_get_name(bufnr)) == path then
      return bufnr
    end
  end
end

-- Puts the original back without asking. Returns true when that worked.
local function put_original_back(change)
  local name = vim.fn.fnamemodify(change.path, ":~:.")
  local bufnr = buffer_of(change.path)
  if bufnr and vim.bo[bufnr].modified then
    notify(name .. ": save or undo your own changes first", vim.log.levels.WARN)
    return false
  end
  if read_file(change.path) ~= change.current then
    notify(name .. ": the file changed in the meantime, try again", vim.log.levels.WARN)
    return false
  end

  if change.status == "new" then
    local ok, reason = os.remove(change.path)
    if not ok then
      notify("Could not delete the file: " .. reason, vim.log.levels.ERROR)
      return false
    end
    if bufnr then vim.api.nvim_buf_delete(bufnr, { force = true }) end
  else
    local file, reason = io.open(change.path, "wb")
    if not file then
      notify("Could not write the file: " .. reason, vim.log.levels.ERROR)
      return false
    end
    file:write(change.original)
    file:close()
    vim.cmd.checktime()
  end
  forget(change)
  return true
end

-- Returns true when the user confirmed and the original was put back
local function restore(change)
  local name = vim.fn.fnamemodify(change.path, ":~:.")
  local question = change.status == "new" and ("Delete %s? Claude created it."):format(name)
    or ("Restore the original of %s?"):format(name)
  return vim.fn.confirm(question, "&Yes\n&No", 2) == 1 and put_original_back(change)
end

local function open_scratch_buffer(lines, filetype)
  local bufnr = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].bufhidden = "wipe"
  vim.bo[bufnr].filetype = filetype
  vim.bo[bufnr].modifiable = false
  return bufnr
end

-- Goes back to the list when a file is done
local function finish_review_of_file(session)
  close_diff_tab()
  if #changed_files(session) > 0 then
    show_session(session)
  else
    notify "All changes are reviewed"
  end
end

-- The files that a diff can show, and the position of one of them
local function files_with_diff(session, path)
  local changes = vim.tbl_filter(function(change) return change.status ~= "deleted" end, changed_files(session))
  for index, change in ipairs(changes) do
    if change.path == path then return changes, index end
  end
  return changes, 0
end

-- Original on the left, current file on the right, in a new tab.
-- Starts at the first change, or at the last one with start_at_end.
local function open_diff(change, session, start_at_end)
  if change.status == "deleted" then
    notify("This file no longer exists. Press R in the list to restore it.", vim.log.levels.WARN)
    return
  end
  vim.cmd.tabedit(vim.fn.fnameescape(change.path))
  vim.t.claude_review = { path = change.path, session = session }
  local after_window, after_buffer = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  local line_break = vim.bo.fileformat == "dos" and "\r\n" or "\n"
  local original = (change.original or ""):gsub("\r\n", "\n")
  local original_lines = vim.split((original:gsub("\n$", "")), "\n", { plain = true })
  vim.cmd.diffthis()

  vim.cmd "leftabove vsplit"
  local before_window = vim.api.nvim_get_current_win()
  local before_buffer = open_scratch_buffer(original_lines, vim.bo.filetype)
  vim.api.nvim_win_set_buf(before_window, before_buffer)
  vim.cmd.diffthis()
  vim.api.nvim_set_current_win(after_window)
  local files, position = files_with_diff(session, change.path)
  local deleted_count = #changed_files(session) - #files
  local files_left = ("file %d of %d left"):format(position, #files)
  if deleted_count > 0 then files_left = files_left .. (", and %d deleted"):format(deleted_count) end
  set_diff_titles(before_window, after_window, change.path, files_left)

  local view = {
    before_window = before_window,
    before_buffer = before_buffer,
    after_window = after_window,
    after_buffer = after_buffer,
    may_change = function()
      if vim.bo[after_buffer].modified then notify("Save this file first", vim.log.levels.WARN) end
      return not vim.bo[after_buffer].modified
    end,
    -- The accepted change becomes part of the original, so it stays off the list
    accepted = function(lines)
      local file = vim.uv.fs_stat(change.original_file) and io.open(change.original_file, "wb")
      if not file then return end
      file:write(table.concat(lines, line_break) .. (original:sub(-1) == "\n" and line_break or ""))
      file:close()
    end,
    -- Rejecting a file that Claude created means deleting it
    reject = function()
      if change.status ~= "new" then return false end
      M.deny_current()
      return true
    end,
    -- Without autocommands, so that format on save does not add other changes
    rejected = function()
      vim.api.nvim_buf_call(after_buffer, function() vim.cmd "silent noautocmd write" end)
    end,
    finish = function()
      forget(change)
      finish_review_of_file(session)
    end,
    open_other_file = function(direction)
      local current_files, current_position = files_with_diff(session, change.path)
      local other = current_files[current_position + direction]
      if not other then return false end
      if vim.bo[after_buffer].modified then
        notify("Save this file first", vim.log.levels.WARN)
        return true
      end
      close_diff_tab()
      open_diff(other, session, direction < 0)
      return true
    end,
  }
  diff_view.attach(view)
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = before_buffer,
    once = true,
    callback = function() diff_view.detach(view) end,
  })
  if start_at_end then
    diff_view.go_to_last_change(view)
  else
    diff_view.go_to_first_change(view)
  end
end

local function diff_text(change)
  if (change.original or ""):find "%z" or (change.current or ""):find "%z" then return "Binary file" end
  return text_diff(change.original or "", change.current or "", { ctxlen = 3 })
end

-- Returns true when the user confirmed
local function keep_all(session)
  local changes = changed_files(session)
  local question = ("Keep all changes in %d files? Their originals are deleted."):format(#changes)
  if #changes == 0 or vim.fn.confirm(question, "&Yes\n&No", 2) ~= 1 then return false end
  vim.tbl_map(forget, changes)
  notify(("Kept the changes in %d files"):format(#changes))
  return true
end

-- Returns true when the user confirmed. Files that could not be restored stay in the list.
local function restore_all(session)
  local changes = changed_files(session)
  if #changes == 0 then return false end
  local new_count = #vim.tbl_filter(function(change) return change.status == "new" end, changes)
  local question = ("Restore the originals of %d files, and delete %d files that Claude created?"):format(
    #changes - new_count,
    new_count
  )
  if vim.fn.confirm(question, "&Yes\n&No", 2) ~= 1 then return false end
  local restored = vim.tbl_filter(put_original_back, changes)
  notify(("Undid the changes in %d of %d files"):format(#restored, #changes))
  return true
end

function show_session(session)
  local function find_items()
    return vim.tbl_map(function(change)
      local name = vim.fn.fnamemodify(change.path, ":~:.")
      return {
        text = name,
        name = name,
        change = change,
        preview = { text = diff_text(change), ft = "diff" },
      }
    end, changed_files(session))
  end

  local function list_title()
    local count = #changed_files(session)
    local files_left = count == 1 and "1 file left" or ("%d files left"):format(count)
    return files_left .. " Enter: diff K/A: keep R/D: restore"
  end

  local function refresh(picker)
    if #changed_files(session) == 0 then
      picker:close()
      notify "All changes are reviewed"
    else
      picker.title = list_title()
      picker:update_titles()
      picker:find()
    end
  end

  require("snacks").picker.pick {
    title = list_title(),
    finder = find_items,
    preview = "preview",
    focus = "list",
    format = function(item)
      local highlight = { new = "Added", changed = "Changed", deleted = "Removed" }
      local status = item.change.status
      return { { ("%-8s "):format(status), highlight[status] }, { item.name } }
    end,
    confirm = function(picker, item)
      picker:close()
      if item then vim.schedule(function() open_diff(item.change, session) end) end
    end,
    actions = {
      keep_change = function(picker, item)
        if not item then return end
        forget(item.change)
        refresh(picker)
      end,
      keep_all_changes = function(picker)
        if keep_all(session) then picker:close() end
      end,
      restore_all_originals = function(picker)
        if restore_all(session) then refresh(picker) end
      end,
      restore_original = function(picker, item)
        if item and restore(item.change) then refresh(picker) end
      end,
    },
    win = {
      list = {
        keys = {
          ["K"] = "keep_change",
          ["A"] = "keep_all_changes",
          ["R"] = "restore_original",
          ["D"] = "restore_all_originals",
        },
      },
    },
  }
end

function close_diff_tab()
  if vim.t.claude_review and #vim.api.nvim_list_tabpages() > 1 then vim.cmd.tabclose() end
end

-- Changes of the newest session that was started in the current folder
function M.show_changes()
  if vim.t.claude_review and vim.bo.modified then
    notify("Save this file first", vim.log.levels.WARN)
    return
  end
  close_diff_tab()
  local newest = sessions_with_changes(vim.uv.fs_realpath(vim.fn.getcwd()))[1]
  if not newest then
    notify "No changes to review from Claude in this folder"
    return
  end
  show_session(newest.session)
end

-- The edits that Claude proposed and that wait for an answer, by the plugin's name for the diff
local function pending_proposals()
  local pending = {}
  for tab_name, proposal in pairs(require("claudecode.diff")._get_active_diffs()) do
    if proposal.status == "pending" then pending[tab_name] = proposal end
  end
  return pending
end

local proposal_views = {} -- by the plugin's name for the diff

-- While single changes are accepted, the BEFORE side shows a copy, because the real file must not
-- change. The plugin expects the real file there when it closes the diff.
local function show_real_file(view)
  if view.before_buffer == view.file_buffer then return end
  if not vim.api.nvim_win_is_valid(view.before_window) or not vim.api.nvim_buf_is_valid(view.file_buffer) then
    return
  end
  vim.api.nvim_win_call(view.before_window, function()
    vim.cmd.diffoff()
    vim.api.nvim_win_set_buf(view.before_window, view.file_buffer)
    vim.cmd.diffthis()
  end)
  view.before_buffer = view.file_buffer
end

local function answer_proposal(tab_name, proposal, accept)
  local diff = require "claudecode.diff"
  if proposal_views[tab_name] then show_real_file(proposal_views[tab_name]) end
  if accept then
    diff._resolve_diff_as_saved(tab_name, proposal.new_buffer)
  else
    diff._resolve_diff_as_rejected(tab_name)
  end
end

-- The proposal on either side of the cursor, or the only one there is
local function current_proposal()
  local pending = pending_proposals()
  local window, bufnr = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  for tab_name, proposal in pairs(pending) do
    if proposal.new_buffer == bufnr or proposal.target_window == window then return tab_name, proposal end
  end
  if vim.tbl_count(pending) == 1 then return next(pending) end
end

local function newest_session()
  if vim.t.claude_review then return vim.t.claude_review.session end
  local newest = sessions_with_changes(vim.uv.fs_realpath(vim.fn.getcwd()))[1]
  return newest and newest.session
end

-- One file: answers the proposed edit, or else keeps or restores the current file of the review list
local function answer_current(accept)
  local tab_name, proposal = current_proposal()
  if tab_name then
    answer_proposal(tab_name, proposal, accept)
    return
  end

  local review = vim.t.claude_review
  local session = newest_session()
  local path = review and review.path or vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0))
  for _, change in ipairs(session and changed_files(session) or {}) do
    if change.path == path then
      if accept then
        forget(change)
        notify("Kept " .. vim.fn.fnamemodify(path, ":~:."))
      elseif not restore(change) then
        return
      end
      if review then finish_review_of_file(session) end
      return
    end
  end
  notify "Claude has no open changes in this file"
end

-- Every proposed edit, or without any, every file of the review list
local function answer_all(accept)
  local answered_count = 0
  for tab_name, proposal in pairs(pending_proposals()) do
    answer_proposal(tab_name, proposal, accept)
    answered_count = answered_count + 1
  end
  if answered_count > 0 then
    notify(("%s proposed edits: %d"):format(accept and "Accepted" or "Denied", answered_count))
    return
  end

  local session = newest_session()
  if not session then
    notify "No changes from Claude in this folder"
    return
  end
  local answer = accept and keep_all or restore_all
  if answer(session) then close_diff_tab() end
end

function M.accept_current() answer_current(true) end
function M.deny_current() answer_current(false) end
function M.accept_all() answer_all(true) end
function M.deny_all() answer_all(false) end

local function attach_proposal(tab_name, path)
  local proposal = require("claudecode.diff")._get_active_diffs()[tab_name]
  if not proposal or not vim.api.nvim_win_is_valid(proposal.target_window or -1) then return end
  local file_buffer = vim.api.nvim_win_get_buf(proposal.target_window)
  local original_lines = vim.api.nvim_buf_get_lines(file_buffer, 0, -1, false)

  local view
  view = {
    before_window = proposal.target_window,
    before_buffer = file_buffer,
    file_buffer = file_buffer,
    after_window = proposal.new_window,
    after_buffer = proposal.new_buffer,
    title = vim.wo[proposal.target_window].winbar, -- the file's window gets its own title back
    before_accept = function()
      if view.before_buffer ~= file_buffer then return end
      local copy = open_scratch_buffer(original_lines, vim.bo[file_buffer].filetype)
      vim.api.nvim_win_call(view.before_window, function()
        local position = vim.fn.winsaveview()
        vim.cmd.diffoff()
        vim.api.nvim_win_set_buf(view.before_window, copy)
        vim.cmd.diffthis()
        vim.fn.winrestview(position)
      end)
      view.before_buffer = copy
      diff_view.map_keys(copy)
      set_diff_titles(view.before_window, view.after_window, path, "proposed by Claude")
    end,
    -- With every change rejected, nothing is left to write
    finish = function()
      local result = vim.api.nvim_buf_get_lines(view.after_buffer, 0, -1, false)
      answer_proposal(tab_name, proposal, not vim.deep_equal(result, original_lines))
    end,
  }
  proposal_views[tab_name] = view
  diff_view.attach(view)
  set_diff_titles(view.before_window, view.after_window, path, "proposed by Claude")
end

-- Titles and keys for the diffs that claudecode.nvim opens when Claude proposes an edit
function M.setup_proposals()
  local group = vim.api.nvim_create_augroup("user_claude_proposals", { clear = true })
  vim.api.nvim_create_autocmd({ "BufWinEnter", "FileType" }, {
    group = group,
    callback = vim.schedule_wrap(put_diff_titles_back),
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "ClaudeCodeDiffOpened",
    callback = function(event) attach_proposal(event.data.tab_name, event.data.file_path) end,
  })
  vim.api.nvim_create_autocmd("User", {
    group = group,
    pattern = "ClaudeCodeDiffClosed",
    callback = function(event)
      local view = proposal_views[event.data.tab_name]
      if not view then return end
      proposal_views[event.data.tab_name] = nil
      local copy_was_shown = view.before_buffer ~= view.file_buffer
      show_real_file(view) -- when the diff was closed in another way, for example with :w
      diff_view.detach(view)
      if vim.api.nvim_win_is_valid(view.before_window) then
        vim.w[view.before_window].claude_diff_title = nil
        vim.wo[view.before_window].winbar = view.title
        if copy_was_shown then vim.api.nvim_win_call(view.before_window, function() vim.cmd.diffoff() end) end
      end
    end,
  })
end

-- Choose from all sessions, in any folder
function M.choose_session()
  local sessions = sessions_with_changes()
  if #sessions == 0 then
    notify "No sessions with changes to review"
    return
  end
  vim.ui.select(sessions, {
    prompt = "Claude sessions with changes",
    format_item = function(session)
      local folder = vim.fn.fnamemodify(session.folder, ":~")
      return ("%s  %s  (%d files)"):format(os.date("%d %b %H:%M", session.time), folder, session.file_count)
    end,
  }, function(session)
    if session then show_session(session.session) end
  end)
end

return M
