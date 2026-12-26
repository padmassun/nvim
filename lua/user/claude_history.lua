-- The history of accepted and rejected changes, and undoing them (used by claude_review.lua).
--
-- Each answer is one small file, next to the records of its session, so it is deleted together with
-- them, 14 days after the last use of the session:
--     ~/.cache/claude-changes/<session id>/history/<time>.json    what was answered, and when
--     ~/.cache/claude-changes/<session id>/history/content/<hash> file contents, each stored once
--
-- An answer holds the "state" of its file before and after it:
--   original   the text that Claude's version is compared with
--   current    the file on disk
-- When they are equal, nothing is left to review. Accepting changes the original and rejecting
-- changes the current file. Undo takes back only what the answer changed, so it also works after
-- other answers or edits in the same file, unless those changed the same lines.

local M = {}

function M.read_file(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local content = file:read "*a"
  file:close()
  return content
end

function M.read_json(path)
  local ok, data = pcall(vim.json.decode, M.read_file(path) or "")
  return ok and data or nil
end

-- The paths of the .json files in a folder. (glob() would treat special characters in the path as a
-- pattern, and finds nothing then.)
function M.json_files(folder)
  local files = {}
  for name in vim.fs.dir(folder) do
    if name:find "%.json$" then table.insert(files, folder .. "/" .. name) end
  end
  return files
end

-- Returns true, or false and the reason
local function write_file(path, content)
  local file, reason = io.open(path, "wb")
  if not file then return false, reason end
  local written, write_reason = file:write(content)
  local closed, close_reason = file:close()
  return written ~= nil and closed == true, write_reason or close_reason
end

-- Through another file, so that a crash never leaves half a file
local function write_json(path, data)
  local temporary_path = path .. ".tmp"
  local ok, reason = write_file(temporary_path, vim.json.encode(data))
  if ok then
    ok, reason = vim.uv.fs_rename(temporary_path, path) -- os.rename cannot replace a file on Windows
  end
  return ok, reason
end

local function original_file_of(record_file) return (record_file:gsub("%.json$", ".orig")) end

-- When a record was made. This tells which session changed a file first.
function M.time_of(record_file)
  local status = vim.uv.fs_stat(record_file)
  return status and status.mtime.sec + status.mtime.nsec / 1e9
end

-- original and current are nil when the file did not exist or does not exist. Returns nil when the
-- copy of the original is missing.
function M.state_of(path, record_file)
  local status = vim.uv.fs_stat(path)
  local state = {
    current = M.read_file(path),
    mode = status and status.mode % 4096,
    recorded = M.time_of(record_file),
  }
  local record = M.read_json(record_file)
  if not record then
    state.original = state.current
  elseif record.existed then
    state.original = M.read_file(original_file_of(record_file))
    if not state.original then return nil end
  end
  return state
end

local function save_content(history_folder, content)
  if not content then return nil end
  local hash = vim.fn.sha256(content)
  local path = history_folder .. "/content/" .. hash
  if not vim.uv.fs_stat(path) then assert(write_file(path, content)) end
  return hash
end

local function load_state(entry, name)
  local function load(hash) return hash and M.read_file(vim.fs.dirname(entry.file) .. "/content/" .. hash) end
  local saved = entry[name]
  local state = { original = load(saved.original), current = load(saved.current) }
  state.mode, state.recorded = saved.mode, saved.recorded
  local is_complete = (state.original ~= nil) == (saved.original ~= nil)
    and (state.current ~= nil) == (saved.current ~= nil)
  return is_complete and state or nil
end

-- The change that was answered, as the text before and after it
local function answered_change(entry)
  local before, after = load_state(entry, "before"), load_state(entry, "after")
  if not before or not after then return nil end
  if entry.accepted then return before.original or "", after.original or "" end
  return after.current or "", before.current or ""
end

function M.diff_of(entry)
  local old, new = answered_change(entry)
  if not old then return "The saved content is missing" end
  if old:find "%z" or new:find "%z" then return "Binary file" end
  return (vim.text and vim.text.diff or vim.diff)(old, new, { ctxlen = 3 })
end

local last_time = 0

local function new_id()
  local seconds, microseconds = vim.uv.gettimeofday()
  last_time = math.max(seconds * 1000000 + microseconds, last_time + 1) -- never the same one twice
  return ("%d"):format(last_time)
end

-- Answers with the same group are undone together
function M.new_group() return new_id() end

-- answer: { path, record_file, before = state from before the answer, accepted, whole_file, line, group }
-- A problem here never stops the answer itself.
function M.save(answer)
  local ok, reason = pcall(function()
    local after = assert(M.state_of(answer.path, answer.record_file), "the original is missing")
    local before = answer.before
    if before.original == after.original and before.current == after.current then return end

    local folder = vim.fs.dirname(answer.record_file) .. "/history"
    vim.fn.mkdir(folder .. "/content", "p", tonumber("700", 8))
    local function save_state(state)
      return {
        original = save_content(folder, state.original),
        current = save_content(folder, state.current),
        mode = state.mode,
        recorded = state.recorded,
      }
    end
    local id = new_id()
    local entry = {
      time = os.time(),
      path = answer.path,
      record_name = vim.fs.basename(answer.record_file),
      accepted = answer.accepted,
      whole_file = answer.whole_file,
      line = answer.line or 1,
      group = answer.group or id,
      before = save_state(before),
      after = save_state(after),
    }
    assert(write_json(("%s/%s.json"):format(folder, id), entry))
  end)
  if not ok then vim.notify("Could not save this answer, so it cannot be undone: " .. reason, vim.log.levels.WARN) end
end

-- The answers of these record folders, the newest first
function M.entries(records_folders)
  local entries = {}
  for _, records_folder in ipairs(records_folders) do
    for _, file in ipairs(M.json_files(records_folder .. "/history")) do
      local entry = M.read_json(file)
      if entry and entry.path then
        entry.file, entry.id = file, vim.fn.fnamemodify(file, ":t:r")
        entry.records_folder = records_folder
        entry.record_file = records_folder .. "/" .. entry.record_name
        table.insert(entries, entry)
      end
    end
  end
  table.sort(entries, function(first, second) return first.id > second.id end)
  return entries
end

-- Takes the step from "after" back to "before" out of a text that can have other changes as well.
-- Returns true and the new text (nil for no file), or false when that is not possible.
local function take_back(text, after, before)
  if text == after then return true, before end
  if before == after then return true, text end
  if not text or not after or not before then return false end

  local folder = vim.fn.tempname()
  vim.fn.mkdir(folder, "p", tonumber("700", 8))
  local files = { folder .. "/text", folder .. "/after", folder .. "/before" }
  local ok = write_file(files[1], text) and write_file(files[2], after) and write_file(files[3], before)
  local result = ok and vim.system({ "git", "merge-file", "-p", unpack(files) }, { text = false }):wait()
  vim.fn.delete(folder, "rf")
  if not result or result.code ~= 0 then return false end -- 1 or more: the number of conflicts
  return true, result.stdout or ""
end

-- Puts the change of one answer back in the review list. Returns true, or false and the reason.
function M.undo(entry)
  if entry.undone then return false, "this was already undone" end
  local before, after = load_state(entry, "before"), load_state(entry, "after")
  local now = M.state_of(entry.path, entry.record_file)
  if not before or not after or not now then return false, "the saved content is missing" end

  local original_ok, original = take_back(now.original, after.original, before.original)
  local current_ok, current = take_back(now.current, after.current, before.current)
  if not original_ok or not current_ok then return false, "the same lines were changed again after your answer" end

  if current ~= now.current then
    local ok, reason
    if current then
      vim.fn.mkdir(vim.fs.dirname(entry.path), "p")
      ok, reason = write_file(entry.path, current)
      if ok and not now.current and before.mode then vim.uv.fs_chmod(entry.path, before.mode) end
    else
      ok, reason = os.remove(entry.path)
    end
    if not ok then return false, reason end
  end

  if original == current then
    os.remove(entry.record_file)
    os.remove(original_file_of(entry.record_file))
  else
    -- The record last, so that a record without its copy never shows up
    if original then
      local ok, reason = write_file(original_file_of(entry.record_file), original)
      if not ok then return false, reason end
    end
    local ok, reason = write_json(entry.record_file, { path = entry.path, existed = original ~= nil })
    if not ok then return false, reason end
    if before.recorded then vim.uv.fs_utime(entry.record_file, before.recorded, before.recorded) end
  end

  entry.undone = os.time()
  local saved = M.read_json(entry.file)
  if saved then
    saved.undone = entry.undone
    saved.undone_current = current and vim.fn.sha256(current) -- for record_shell_changes.py
    write_json(entry.file, saved)
  end
  return true
end

return M
