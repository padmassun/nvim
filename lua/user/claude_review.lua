-- Review the files that Claude changed in a session, with or without git.
--
-- The Claude Code hook claude/record_original.py keeps a copy of each file before Claude first
-- edits it. This module compares those copies with the files on disk. "Keep" and "restore" both
-- delete the copy, so the next edit by Claude starts a new comparison. claude_history.lua remembers
-- these answers and can undo them.
--
-- claude/record_shell_changes.py does the same for files that Claude changes through shell commands.
--
-- What one review lists is called a session here, and is one of:
--   { records_folder, only_files_in }   one session of Claude, or only its files in a folder
--   { members = { ... } }               several of those together, with one entry for each file
--   { git = repository }                the unstaged changes of a repository (claude_git.lua)

local M = {}

local cache_folder = (vim.env.XDG_CACHE_HOME or vim.uv.os_homedir() .. "/.cache") .. "/claude-changes"
local claude_git = require "user.claude_git"
local diff_view = require "user.claude_diff_view"
local history = require "user.claude_history"
local sidebar = require "user.claude_sidebar"
local text_diff = vim.text and vim.text.diff or vim.diff

local close_diff_tab, open_diff, show_session, undo_last_group, keep_all, restore_all -- defined below
local open_list -- the picker with the changed files, also after it was closed
local skipped_by_undo = {} -- answers that could not be undone, so that undo goes on with older ones

local function notify(message, level) vim.notify(message, level or vim.log.levels.INFO, { title = "Claude changes" }) end

-- Title bars above the two sides of a diff. "%" is a special character there, so it is doubled.
local function set_title(window, title)
  if not window or not vim.api.nvim_win_is_valid(window) then return end
  vim.w[window].claude_diff_title = { text = title, buffer = vim.api.nvim_win_get_buf(window) }
  vim.wo[window].winbar = title
end

-- "%<" is where a title is cut off when it is too long, so that the label always fits.
local function set_diff_titles(before_window, after_window, path, after_text, label)
  local name = vim.fn.fnamemodify(path, ":t"):gsub("%%", "%%%%")
  set_title(before_window, "%#DiagnosticError#%= BEFORE: " .. name .. " %=%*")
  local after_title = "%#DiagnosticOk#%=%< AFTER: " .. name .. "  (" .. after_text .. ") %=%*"
  set_title(after_window, after_title .. (label or claude_git.label(false)))
end

-- Title of the single window of the line by line mode
local function set_inline_title(window, path, text, label)
  local name = vim.fn.fnamemodify(path, ":t"):gsub("%%", "%%%%")
  local title = "%#DiagnosticError#%=%<BEFORE%* / %#DiagnosticOk#AFTER: " .. name .. "  (" .. text .. ")%=%*"
  set_title(window, title .. (label or claude_git.label(false)))
end

-- Keeps the titles of a diff when a file finishes loading in its windows
local function put_diff_titles_back()
  for _, window in ipairs(vim.api.nvim_list_wins()) do
    local title = vim.w[window].claude_diff_title
    if title and title.buffer == vim.api.nvim_win_get_buf(window) then vim.wo[window].winbar = title.text end
  end
end

local read_file, read_json = history.read_file, history.read_json

-- The files that one session of Claude recorded
local function recorded_files(session)
  local records = {}
  for _, record_file in ipairs(history.json_files(session.records_folder)) do
    local record = read_json(record_file)
    local is_wanted = record
      and record.path
      and (not session.only_files_in or vim.fs.relpath(session.only_files_in, record.path))
    if is_wanted then
      local original_file = record_file:gsub("%.json$", ".orig")
      local original = record.existed and read_file(original_file) or nil
      -- Without its copy, an existing file would look new, and restoring it would delete it
      local copy_is_missing = record.existed and original == nil
      if not copy_is_missing then
        table.insert(records, {
          path = record.path,
          original = original,
          record_file = record_file,
          original_file = original_file,
        })
      end
    end
  end
  return records
end

-- The files of a session that differ from their original
local function changed_files(session)
  if session.git then return claude_git.changes(session.git) end

  local records_of = {} -- by path
  for _, member in ipairs(session.members or { session }) do
    for _, record in ipairs(recorded_files(member)) do
      records_of[record.path] = records_of[record.path] or {}
      table.insert(records_of[record.path], record)
    end
  end

  local changes = {}
  for path, records in pairs(records_of) do
    if #records > 1 then
      -- The first session has the original from before all of them
      for _, record in ipairs(records) do
        record.time = history.time_of(record.record_file) or 0
      end
      table.sort(records, function(first, second) return first.time < second.time end)
    end
    local change = records[1]
    change.current = read_file(path)
    if change.original ~= change.current then
      change.status = change.original == nil and "new" or change.current == nil and "deleted" or "changed"
      change.later_records = vim.list_slice(records, 2)
      table.insert(changes, change)
    end
  end
  table.sort(changes, function(first, second) return first.path < second.path end)
  return changes
end

-- Whether a session has a record of a file in the folder
local function has_record_in(records_folder, folder)
  for _, record_file in ipairs(history.json_files(records_folder)) do
    local record = read_json(record_file)
    if record and record.path and vim.fs.relpath(folder, record.path) then return true end
  end
  return false
end

-- All sessions. With a folder: only sessions that were started in it, in a folder above it or in a
-- folder below it, or that changed files in it. From a folder above or elsewhere, only the files in
-- "folder" count.
local function find_sessions(folder)
  local sessions = {}
  for name in vim.fs.dir(cache_folder) do
    local records_folder = cache_folder .. "/" .. name
    local info = read_json(records_folder .. "/session.json")
    local started_above = info and folder and info.folder ~= folder and vim.fs.relpath(info.folder, folder) ~= nil
    local started_in = info and folder and vim.fs.relpath(folder, info.folder) ~= nil
    local from_elsewhere = info
      and folder
      and not started_above
      and not started_in
      and has_record_in(records_folder, folder)
    if info and (not folder or started_above or started_in or from_elsewhere) then
      local only_files_in = (started_above or from_elsewhere) and folder or nil
      table.insert(sessions, {
        session = { records_folder = records_folder, only_files_in = only_files_in },
        folder = info.folder,
      })
    end
  end
  return sessions
end

-- The newest first, for the same folders as find_sessions
local function sessions_with_changes(folder)
  local sessions = {}
  for _, found in ipairs(find_sessions(folder)) do
    found.file_count = #changed_files(found.session)
    if found.file_count > 0 then
      local status = vim.uv.fs_stat(found.session.records_folder)
      found.time = status and status.mtime.sec or 0
      table.insert(sessions, found)
    end
  end
  table.sort(sessions, function(first, second) return first.time > second.time end)
  return sessions
end

-- An answer in a merged review is for all sessions, so only the first record stays in use
local function forget_later_records(change)
  for _, record in ipairs(change.later_records or {}) do
    os.remove(record.record_file)
    os.remove(record.original_file)
  end
  change.later_records = {}
end

local function forget(change)
  os.remove(change.record_file)
  os.remove(change.original_file)
  forget_later_records(change)
end

-- Accepting a whole file as a Git change also accepts what Claude recorded of it. Not in the history,
-- because the undo of that answer puts the records back.
function claude_git.accept_records(path)
  local removed = {}
  for name in vim.fs.dir(cache_folder) do
    for _, record in ipairs(recorded_files { records_folder = cache_folder .. "/" .. name }) do
      if record.path == path then
        local time = history.time_of(record.record_file)
        for _, file in ipairs { record.original_file, record.record_file } do -- the record last, for the undo
          table.insert(removed, { file = file, content = read_file(file), time = time })
          os.remove(file)
        end
      end
    end
  end
  return function()
    for _, saved in ipairs(removed) do
      local file = saved.content and io.open(saved.file, "wb")
      if file then
        file:write(saved.content)
        file:close()
        vim.uv.fs_utime(saved.file, saved.time, saved.time)
      end
    end
  end
end

-- Accepts a whole file. With stage, which is only for Git changes, it is staged too. Returns true when that
-- worked. Files with the same group are undone together.
local function keep(change, group, stage)
  if change.git then return (stage and claude_git.stage_file or claude_git.accept_file)(change, group) end
  local before = history.state_of(change.path, change.record_file)
  forget(change)
  history.save {
    path = change.path,
    record_file = change.record_file,
    before = before,
    accepted = true,
    whole_file = true,
    group = group,
  }
  return true
end

-- The buffer that shows a file, or nil. (bufnr() would treat the path as a pattern.)
local function buffer_of(path)
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(bufnr) and vim.uv.fs_realpath(vim.api.nvim_buf_get_name(bufnr)) == path then
      return bufnr
    end
  end
end

-- Puts the original back without asking. Returns true when that worked. Files with the same group are
-- undone together.
local function put_original_back(change, group)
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

  local before = history.state_of(change.path, change.record_file)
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
  history.save {
    path = change.path,
    record_file = change.record_file,
    before = before,
    accepted = false,
    whole_file = true,
    group = group,
  }
  return true
end

-- Rejects a file. Returns true when the user confirmed and the original was put back. Git changes are only
-- left unstaged, so that does not ask.
local function restore(change)
  if change.git then return claude_git.leave_file(change) end
  local name = vim.fn.fnamemodify(change.path, ":~:.")
  local question = change.status == "new" and ("Delete %s? Claude created it."):format(name)
    or ("Restore the original of %s?"):format(name)
  return vim.fn.confirm(question, "&Yes\n&No", 2) == 1 and put_original_back(change)
end

-- The buffer is deleted soon after its window closes. With bufhidden=wipe, Neovim 0.13 crashes: while the
-- window closes it has no buffer, and render-markdown then calls win_findbuf(), which does not expect that.
local function open_scratch_buffer(lines, filetype)
  local bufnr = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].bufhidden = "hide"
  vim.bo[bufnr].filetype = filetype
  vim.bo[bufnr].modifiable = false
  vim.api.nvim_create_autocmd("BufHidden", {
    buffer = bufnr,
    callback = vim.schedule_wrap(function()
      if vim.api.nvim_buf_is_valid(bufnr) and #vim.fn.win_findbuf(bufnr) == 0 then
        vim.api.nvim_buf_delete(bufnr, { force = true })
      end
    end),
  })
  return bufnr
end

-- The files that a diff can show, and the position of one of them
local function files_with_diff(session, path)
  local changes = vim.tbl_filter(function(change) return change.status ~= "deleted" end, changed_files(session))
  for index, change in ipairs(changes) do
    if change.path == path then return changes, index end
  end
  return changes, 0
end

local function notify_all_reviewed() notify "All changes are reviewed. <Leader>au undoes the last answer." end

-- When a file is done: opens the next one that is left, or from the end the first one. Goes back to
-- the list when only deleted files are left, because those have no diff.
local function finish_review_of_file(session, path)
  close_diff_tab()
  local files = files_with_diff(session)
  for _, change in ipairs(files) do
    if change.path > path then
      open_diff(change, session)
      return
    end
  end
  if files[1] then
    open_diff(files[1], session)
  elseif #changed_files(session) > 0 then
    show_session(session)
  else
    notify_all_reviewed()
  end
end

-- The number of added and removed lines of a file
local function line_counts(change)
  if change.added then return change.added, change.removed end
  local function with_end(text)
    text = (text or ""):gsub("\r\n", "\n")
    return (text == "" or text:sub(-1) == "\n") and text or text .. "\n"
  end
  local added, removed = 0, 0
  for _, hunk in ipairs(text_diff(with_end(change.original), with_end(change.current), { result_type = "indices" })) do
    removed, added = removed + hunk[2], added + hunk[4]
  end
  return added, removed
end

local function sidebar_items(session)
  return vim.tbl_map(function(change)
    local added, removed = line_counts(change)
    local name = vim.fn.fnamemodify(change.path, ":~:.")
    return { path = change.path, name = name, status = change.status, added = added, removed = removed, change = change }
  end, changed_files(session))
end

local function has_unsaved_diff()
  local review = vim.t.claude_review
  local bufnr = review and buffer_of(review.path)
  if bufnr and vim.bo[bufnr].modified then
    notify("Save this file first", vim.log.levels.WARN)
    return true
  end
  return false
end

-- After an answer from the list: the next file when the open one is done, or else the list again
local function after_sidebar_answer(session)
  local path = vim.t.claude_review.path
  for _, change in ipairs(changed_files(session)) do
    if change.path == path then
      sidebar.refresh()
      return
    end
  end
  finish_review_of_file(session, path)
end

local function sidebar_actions(session)
  local function accept(change, stage)
    if not change or has_unsaved_diff() then return end
    if keep(change, nil, stage) then after_sidebar_answer(session) end
  end
  local function accept_all(stage)
    if not has_unsaved_diff() and keep_all(session, stage) then close_diff_tab() end
  end
  local function reject(change)
    if not change or has_unsaved_diff() then return end
    if restore(change) then after_sidebar_answer(session) end
  end
  local function reject_all()
    if not has_unsaved_diff() and restore_all(session) then after_sidebar_answer(session) end
  end
  local actions = {
    ["<CR>"] = {
      function(change)
        if not change then return end
        if change.status == "deleted" then
          notify(
            "This file no longer exists. Press "
              .. (change.git and "a to accept that, s to stage it." or "r to restore it.")
          )
          return
        end
        if has_unsaved_diff() then return end
        close_diff_tab()
        open_diff(change, session)
      end,
      "Open the diff",
    },
    a = { function(change) accept(change) end, "Accept the file" },
    d = { reject, "Deny the file" },
    r = { reject, "Reject the file, the same as d" },
    A = { function() accept_all() end, "Accept all files" },
    D = { reject_all, "Deny all files" },
    R = { reject_all, "Reject all files, the same as D" },
    u = { function() M.undo(session) end, "Undo the last answer" },
    q = {
      function()
        if not has_unsaved_diff() then close_diff_tab() end
      end,
      "Close the review",
    },
  }
  if session.git then
    actions.s = { function(change) accept(change, true) end, "Stage and accept the file" }
    actions.S = { function() accept_all(true) end, "Stage and accept all files" }
  end
  return actions
end

-- Original on the left, current file on the right, in a new tab.
-- Starts at the first change, or at the last one with start_at_end. Returns the view.
function open_diff(change, session, start_at_end)
  if change.status == "deleted" then
    notify("This file no longer exists. Press d in the list to restore it.", vim.log.levels.WARN)
    return
  end
  if change.git then claude_git.load(change) end
  vim.cmd.tabedit(vim.fn.fnameescape(change.path))
  vim.t.claude_review = { path = change.path, session = session }
  local after_window, after_buffer = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  local line_break = vim.bo.fileformat == "dos" and "\r\n" or "\n"
  local original = (change.original or ""):gsub("\r\n", "\n")
  local original_lines = vim.split((original:gsub("\n$", "")), "\n", { plain = true })
  -- A diff shows the whole text. This also has to be off before the split: with it on, Neovim asks treesitter line by line
  -- what is hidden, which can freeze it for minutes in a Markdown file of 25000 lines.
  vim.wo[0][0].conceallevel = 0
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
  local label = claude_git.label(session.git ~= nil)
  set_diff_titles(before_window, after_window, change.path, files_left, label)
  sidebar.open {
    title = session.git and "Changes" or session.members and "All sessions" or "Claude changes",
    label = label,
    path = change.path,
    list = function() return sidebar_items(session) end,
    actions = sidebar_actions(session),
  }

  local answer -- the one that is being given, until it is saved in the history
  local function save_answer()
    if answer then history.save(answer) end
    answer = nil
  end

  local view = {
    path = change.path,
    before_window = before_window,
    before_buffer = before_buffer,
    after_window = after_window,
    after_buffer = after_buffer,
    show_inline_title = function(window) set_inline_title(window, change.path, files_left, label) end,
    may_change = function()
      if vim.bo[after_buffer].modified then notify("Save this file first", vim.log.levels.WARN) end
      return not vim.bo[after_buffer].modified
    end,
    before_answer = function(accept, line)
      answer = {
        path = change.path,
        record_file = change.record_file,
        before = history.state_of(change.path, change.record_file),
        accepted = accept,
        whole_file = false,
        line = line,
      }
    end,
    undo = function() M.undo(session) end,
    close = function()
      if not has_unsaved_diff() then close_diff_tab() end
    end,
    -- The accepted change becomes part of the original, so it stays off the list
    accepted = function(lines)
      local file = vim.uv.fs_stat(change.original_file) and io.open(change.original_file, "wb")
      if not file then return end
      forget_later_records(change)
      file:write(table.concat(lines, line_break) .. (original:sub(-1) == "\n" and line_break or ""))
      file:close()
      save_answer()
      sidebar.refresh()
    end,
    -- Rejecting a file that Claude created means deleting it
    reject = function()
      if change.status ~= "new" then return false end
      M.deny_current()
      return true
    end,
    -- Without autocommands, so that format on save does not add other changes
    rejected = function()
      forget_later_records(change)
      vim.api.nvim_buf_call(after_buffer, function() vim.cmd "silent noautocmd write" end)
      save_answer()
      sidebar.refresh()
    end,
    finish = function()
      forget(change)
      save_answer()
      finish_review_of_file(session, change.path)
    end,
    open_other_file = function(direction, start_at_end)
      local current_files, current_position = files_with_diff(session, change.path)
      local other = current_files[current_position + direction]
      if not other then return false end
      if vim.bo[after_buffer].modified then
        notify("Save this file first", vim.log.levels.WARN)
        return true
      end
      close_diff_tab()
      open_diff(other, session, start_at_end)
      return true
    end,
  }
  if change.git then
    view.answer = function(hunk, kind, is_last)
      -- An empty BEFORE side has nothing to divide the change by
      if (change.original or "") == "" then
        if kind == "reject" then return restore(change) and "file" or nil end
        return keep(change, nil, kind == "stage") and "file" or nil
      end
      if not claude_git.answer_hunk(change, hunk, kind, is_last) then return nil end
      sidebar.refresh()
      return "change"
    end
    view.finish = function() finish_review_of_file(session, change.path) end
  end
  diff_view.attach(view)
  -- At once and only one time: the same file can be opened again before the buffer is deleted
  local is_detached = false
  vim.api.nvim_create_autocmd({ "BufHidden", "BufWipeout" }, {
    buffer = before_buffer,
    callback = function()
      if is_detached then return end
      is_detached = true
      diff_view.detach(view)
    end,
  })
  if start_at_end then
    diff_view.go_to_last_change(view)
  else
    diff_view.go_to_first_change(view)
  end
  if change.git and change.original and #claude_git.hunks(change.original, change.current) == 0 then
    notify "Only the line endings or the permissions differ. s in the list stages the file."
  end
  return view
end

local function diff_text(change)
  if (change.original or ""):find "%z" or (change.current or ""):find "%z" then return "Binary file" end
  return text_diff(change.original or "", change.current or "", { ctxlen = 3 })
end

-- Returns true when the user confirmed. stage is only for Git changes.
function keep_all(session, stage)
  local changes = changed_files(session)
  local question = (
    not session.git and "Keep all changes in %d files?"
    or stage and "Stage and accept all changes in %d files?"
    or "Accept all changes in %d files, without staging them?"
  ):format(#changes)
  if #changes == 0 or vim.fn.confirm(question, "&Yes\n&No", 2) ~= 1 then return false end
  local group = session.git and claude_git.new_group() or history.new_group()
  local kept = vim.tbl_filter(function(change) return keep(change, group, stage) end, changes)
  local message = not session.git and "Kept the changes in %d of %d files"
    or stage and "Staged %d of %d files"
    or "Accepted %d of %d files, not staged"
  notify(message:format(#kept, #changes))
  return true
end

-- Returns true when the user confirmed. Files that could not be restored stay in the list.
function restore_all(session)
  local changes = changed_files(session)
  if #changes == 0 then return false end
  if session.git then
    local group = claude_git.new_group()
    for _, change in ipairs(changes) do
      claude_git.leave_file(change, group)
    end
    notify(("Left %d files unstaged"):format(#changes))
    return true
  end
  local new_count = #vim.tbl_filter(function(change) return change.status == "new" end, changes)
  local question = ("Restore the originals of %d files, and delete %d files that Claude created?"):format(
    #changes - new_count,
    new_count
  )
  if vim.fn.confirm(question, "&Yes\n&No", 2) ~= 1 then return false end
  local group = history.new_group()
  local restored = vim.tbl_filter(function(change) return put_original_back(change, group) end, changes)
  notify(("Undid the changes in %d of %d files"):format(#restored, #changes))
  return true
end

-- Undoes these answers, and says what happened. Returns those that were undone.
local function undo_answers(entries)
  local undone = {}
  for _, entry in ipairs(entries) do
    local name = vim.fn.fnamemodify(entry.path, ":~:.")
    local bufnr = buffer_of(entry.path)
    if bufnr and vim.bo[bufnr].modified then
      notify(name .. ": save or undo your own changes first", vim.log.levels.WARN)
    else
      local ok, reason = history.undo(entry)
      if ok then
        table.insert(undone, entry)
        if bufnr and not vim.uv.fs_stat(entry.path) then vim.api.nvim_buf_delete(bufnr, { force = true }) end
      else
        skipped_by_undo[entry.id] = true
        notify(("%s: cannot undo, %s"):format(name, reason), vim.log.levels.WARN)
      end
    end
  end
  vim.cmd.checktime()
  if #undone == 1 then
    local entry = undone[1]
    local what = entry.whole_file and vim.fn.fnamemodify(entry.path, ":~:.")
      or ("%s line %d"):format(vim.fn.fnamemodify(entry.path, ":~:."), entry.line)
    notify(("Undid: %s %s"):format(entry.accepted and "accept" or "deny", what))
  elseif #undone > 1 then
    notify(("Undid: %s %d files"):format(undone[1].accepted and "accept" or "deny", #undone))
  end
  return undone
end

-- Without a session: of all sessions for the current folder
local function answers_of(session)
  local members = session and (session.members or { session })
  if not members then
    local found = find_sessions(vim.uv.fs_realpath(vim.fn.getcwd()))
    members = vim.tbl_map(function(item) return item.session end, found)
  end
  local folders, wanted_folder = {}, {}
  for _, member in ipairs(members) do
    table.insert(folders, member.records_folder)
    wanted_folder[member.records_folder] = member.only_files_in
  end
  return vim.tbl_filter(function(entry)
    local wanted = wanted_folder[entry.records_folder]
    return not wanted or vim.fs.relpath(wanted, entry.path) ~= nil
  end, history.entries(folders))
end

-- Undoes the last answer, which is more than one file after "accept all" or "reject all". Returns
-- what was undone, or nil.
function undo_last_group(session)
  if session and session.git then return claude_git.undo() end
  local last_group
  for _, entry in ipairs(answers_of(session)) do
    if last_group and entry.group ~= last_group[1].group then break end
    if not entry.undone and not skipped_by_undo[entry.id] then
      last_group = last_group or {}
      table.insert(last_group, entry)
    end
  end
  if not last_group then
    notify "Nothing to undo"
    return nil
  end
  local undone = undo_answers(last_group)
  return #undone > 0 and undone or nil
end

-- Opens the diff at the change that is back, or the list for more files or a file without a diff
local function show_undone(undone, session)
  session = session or { records_folder = undone[1].records_folder }
  close_diff_tab()
  for _, change in ipairs(#undone == 1 and changed_files(session) or {}) do
    if change.path == undone[1].path and change.status ~= "deleted" then
      diff_view.go_to_change_at(open_diff(change, session), undone[1].line)
      return
    end
  end
  if #changed_files(session) > 0 then show_session(session) end
end

-- The list of changed files. Enter opens the full diff, to answer single changes.
function show_session(session)
  close_diff_tab()
  open_list = require("user.answer_list").open {
    title = function()
      local kind = session.git and "Changes" or session.members and "All sessions" or "Claude's changes"
      return ("%s: %d left, GIT: %s"):format(kind, #changed_files(session), session.git and "INCLUDED" or "OFF")
    end,
    items = function()
      return vim.tbl_map(function(item)
        item.text = item.name
        return item
      end, sidebar_items(session))
    end,
    format = function(item)
      local letter, highlight = unpack(sidebar.status_letters[item.status])
      return {
        { letter .. " ", highlight },
        { item.name },
        { ("  +%d"):format(item.added), "Added" },
        { (" -%d"):format(item.removed), "Removed" },
      }
    end,
    diff = function(item) return diff_text(session.git and claude_git.load(item.change) or item.change) end,
    open = function(item, close)
      if item.status == "deleted" then
        notify(
          "This file no longer exists. Press "
            .. (session.git and "a to accept that, s to stage it." or "d to restore it.")
        )
        return
      end
      close()
      vim.schedule(function() open_diff(item.change, session) end)
    end,
    accept = function(item) keep(item.change) end,
    stage = session.git and function(item) keep(item.change, nil, true) end,
    reject = function(item) restore(item.change) end,
    accept_all = function() keep_all(session) end,
    stage_all = session.git and function() keep_all(session, true) end,
    reject_all = function() restore_all(session) end,
    undo = function() undo_last_group(session) end,
    when_empty = notify_all_reviewed,
  }
end

function close_diff_tab()
  if vim.t.claude_review and #vim.api.nvim_list_tabpages() > 1 then vim.cmd.tabclose() end
end

-- The Git changes of the current repository, when they are included
local function git_session()
  local repo = claude_git.included and claude_git.current_repo()
  return repo and { git = repo } or nil
end

local function describe(found)
  local folder = vim.fn.fnamemodify(found.folder, ":~")
  return ("%s  %s  (%d files)"):format(os.date("%d %b %H:%M", found.time), folder, found.file_count)
end

-- <Leader>al: the changes in the current folder. Asks when more than one session made some.
function M.show_changes()
  if vim.t.claude_review and vim.bo.modified then
    notify("Save this file first", vim.log.levels.WARN)
    return
  end
  close_diff_tab()
  claude_git.reset()
  local git = git_session()
  if git then
    if #changed_files(git) > 0 then
      show_session(git)
    else
      notify "Everything in this repository is staged, committed or accepted (Git changes are included)"
    end
    return
  end

  local sessions = sessions_with_changes(vim.uv.fs_realpath(vim.fn.getcwd()))
  if #sessions == 0 then
    notify "No changes to review from Claude in this folder"
    return
  end
  if #sessions == 1 then
    show_session(sessions[1].session)
    return
  end
  local merged = { session = { members = vim.tbl_map(function(found) return found.session end, sessions) } }
  vim.ui.select(vim.list_extend({ merged }, sessions), {
    prompt = "Claude sessions with changes",
    format_item = function(item) return item == merged and "All sessions merged" or describe(item) end,
  }, function(item)
    if item then show_session(item.session) end
  end)
end

-- <Leader>ag: review all unstaged changes of the repository, or only those that Claude recorded
function M.toggle_git()
  if vim.t.claude_review and vim.bo.modified then
    notify("Save this file first", vim.log.levels.WARN)
    return
  end
  if not claude_git.current_repo() then
    notify "This folder is not in a Git repository, so there are no Git changes to include"
    return
  end
  claude_git.included = not claude_git.included
  notify(claude_git.included and "Git changes are included in the review" or "Git changes are off")
  local is_list_open = open_list and not open_list.closed
  if is_list_open then open_list:close() end
  -- Later, because the list goes back to the window before it when it closes
  if is_list_open or vim.t.claude_review then vim.schedule(M.show_changes) end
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
  local git = git_session()
  if git then return git end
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
        if vim.bo.modified and change.git then
          notify("Save this file first", vim.log.levels.WARN)
          return
        end
        if not keep(change) then return end
        notify((change.git and "Accepted, not staged: " or "Kept ") .. vim.fn.fnamemodify(path, ":~:."))
      elseif not restore(change) then
        return
      end
      if review then finish_review_of_file(session, path) end
      return
    end
  end
  notify(
    session and session.git and "Nothing is left to review in this file" or "Claude has no open changes in this file"
  )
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
    path = path,
    before_window = proposal.target_window,
    before_buffer = file_buffer,
    file_buffer = file_buffer,
    after_window = proposal.new_window,
    after_buffer = proposal.new_buffer,
    show_inline_title = function(window) set_inline_title(window, path, "proposed by Claude") end,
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
      diff_view.apply_wrap(view)
      set_diff_titles(view.before_window, view.after_window, path, "proposed by Claude")
    end,
    -- With every change rejected, nothing is left to write
    finish = function()
      local result = vim.api.nvim_buf_get_lines(view.after_buffer, 0, -1, false)
      answer_proposal(tab_name, proposal, not vim.deep_equal(result, original_lines))
    end,
  }
  proposal_views[tab_name] = view
  set_diff_titles(view.before_window, view.after_window, path, "proposed by Claude")
  diff_view.attach(view)
end

-- Claude closes all proposed edits when it starts to work on a new message, which rejects them. That is
-- right for its own edits, because it no longer waits for them. But with more than one Claude connected
-- to this Neovim, the others still wait for theirs, so those stay open.
local function keep_proposals_of_other_sessions()
  local diff = require "claudecode.diff"
  if diff.user_original_close_all then return end
  diff.user_original_close_all = diff.close_all_diffs
  diff.close_all_diffs = function(reason, client_id)
    local own_diffs = {}
    for tab_name, proposal in pairs(diff._get_active_diffs()) do
      local is_of_other_session = client_id and proposal.client_id and proposal.client_id ~= client_id
      if not is_of_other_session then
        table.insert(own_diffs, { tab_name = tab_name, order = proposal.open_order or 0 })
      end
    end
    if vim.tbl_count(diff._get_active_diffs()) == #own_diffs then
      return diff.user_original_close_all(reason, client_id)
    end
    table.sort(own_diffs, function(first, second) return first.order > second.order end) -- the newest first
    local closed = vim.tbl_filter(
      function(own) return diff.close_diff_by_tab_name(own.tab_name, client_id) end,
      own_diffs
    )
    return #closed
  end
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
    callback = function(event)
      keep_proposals_of_other_sessions()
      attach_proposal(event.data.tab_name, event.data.file_path)
    end,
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
      if copy_was_shown and vim.api.nvim_win_is_valid(view.before_window) then
        vim.api.nvim_win_call(view.before_window, function() vim.cmd.diffoff() end)
      end
      diff_view.detach(view)
      if vim.api.nvim_win_is_valid(view.before_window) then
        vim.w[view.before_window].claude_diff_title = nil
        vim.wo[view.before_window].winbar = view.title
      end
    end,
  })
end

-- Undoes the last answer and shows the change again. Without a session: of the open diff, or else of
-- all sessions for the current folder.
function M.undo(session)
  local review = vim.t.claude_review
  if review and vim.bo.modified then
    notify("Save this file first", vim.log.levels.WARN)
    return
  end
  session = session or review and review.session or git_session()
  local undone = undo_last_group(session)
  if undone then show_undone(undone, session) end
end

-- All answers for the current folder, the newest first
function M.show_history()
  if vim.t.claude_review and vim.bo.modified then
    notify("Save this file first", vim.log.levels.WARN)
    return
  end
  close_diff_tab() -- an undo from the history would make it out of date
  if #answers_of() == 0 then
    notify "You have not accepted or denied anything in this folder yet"
    return
  end
  require("user.answer_list").open {
    title = "Your answers",
    items = function()
      return vim.tbl_map(function(entry)
        local name = vim.fn.fnamemodify(entry.path, ":~:.")
        local answer = entry.undone and "undone" or entry.accepted and "accepted" or "denied"
        local place = entry.whole_file and " (whole file)" or ":" .. entry.line
        return {
          text = answer .. " " .. name .. place,
          name = name,
          path = entry.path,
          answer = answer,
          place = place,
          entry = entry,
        }
      end, answers_of())
    end,
    format = function(item)
      local highlight = { accepted = "Added", denied = "Removed", undone = "Comment" }
      return {
        { os.date("%d %b %H:%M  ", item.entry.time), "Comment" },
        { ("%-9s "):format(item.answer), highlight[item.answer] },
        { item.name },
        { item.place, "Comment" },
      }
    end,
    diff = function(item) return history.diff_of(item.entry) end,
    open = function(item, close)
      if not vim.uv.fs_stat(item.entry.path) then
        notify "This file no longer exists"
        return
      end
      close()
      vim.schedule(function()
        vim.cmd.edit(vim.fn.fnameescape(item.entry.path))
        vim.api.nvim_win_set_cursor(0, { math.min(item.entry.line, vim.api.nvim_buf_line_count(0)), 0 })
      end)
    end,
    undo = function(item)
      if item then undo_answers { item.entry } end
    end,
  }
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
    format_item = describe,
  }, function(session)
    if session then show_session(session.session) end
  end)
end

return M
