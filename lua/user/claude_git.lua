-- Git changes in the review list (<Leader>ag). Used by claude_review.lua.
--
-- While they are included, the review lists the unstaged and untracked files of the repository,
-- whoever changed them. There are three answers, and none of them writes to a file of the project, or
-- commits:
--   "stage"    accepts the change and stages it
--   "accept"   leaves it unstaged, and does not list it again until Neovim closes
--   "reject"   leaves it unstaged. The next review lists it again
--
-- For each file, "shown" is the text of the BEFORE side. It starts as the staged version. An answer
-- copies the change into it, so the change disappears from the diff. "accepted" is the same without the
-- rejected changes, and the next review starts with it. When the file changes again later, only what is
-- new since the answers is shown.

local M = {}

M.included = false

local LARGEST_FILE_BYTES = 2 * 1024 * 1024
local LIST_IS_VALID_MS = 1000 -- one key press asks for the list several times

local text_diff = vim.text and vim.text.diff or vim.diff

local answered = {} -- by path: { shown, accepted, object, done }, for files with answers. accepted is nil
-- when no change was accepted without staging it, and object is what was staged at that time. done is
-- the stamp_of() the file when nothing was left to answer.
local answers = {} -- the undo steps, the last one at the end
local last_group = 0
local cached -- { repo, time, changes }

-- Set by claude_review.lua. Claude's own records of a file that is accepted completely are accepted as
-- well. Returns a function that puts them back.
M.accept_records = function()
  return function() end
end

local function notify(message, level) vim.notify(message, level or vim.log.levels.INFO, { title = "Claude changes" }) end

local function warn(message) notify(message, vim.log.levels.WARN) end

-- Returns the output, or nil and the reason
local function git(folder, arguments, input)
  local command = { "git", "--literal-pathspecs", "-C", folder }
  -- No optional locks: Claude or a service can use Git at the same time
  local options = { stdin = input, text = false, env = { GIT_OPTIONAL_LOCKS = "0" } }
  local started, process = pcall(vim.system, vim.list_extend(command, arguments), options)
  if not started then return nil, process end
  local result = process:wait()
  if result.code ~= 0 then return nil, vim.trim(result.stderr or "") end
  return result.stdout or ""
end

local function read_file(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local content = file:read "*a"
  file:close()
  return content
end

-- Changes when the file does
local function stamp_of(path)
  local status = vim.uv.fs_lstat(path)
  return status and ("%d.%d.%d"):format(status.mtime.sec, status.mtime.nsec, status.size) or "deleted"
end

-- The repository of the current folder, or nil
function M.current_repo()
  local top = git(vim.fn.getcwd(), { "rev-parse", "--show-toplevel" })
  return top and vim.uv.fs_realpath((top:gsub("\r?\n$", "")))
end

-- ---------------------------------------------------------------- label

local function set_colors()
  vim.api.nvim_set_hl(
    0,
    "ClaudeGitIncluded",
    { fg = "#ffffff", bg = "#2e7d32", ctermfg = 15, ctermbg = 28, bold = true }
  )
  vim.api.nvim_set_hl(0, "ClaudeGitOff", { fg = "#ffffff", bg = "#c62828", ctermfg = 15, ctermbg = 160, bold = true })
end
set_colors()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("user_claude_git", { clear = true }),
  callback = set_colors,
})

-- For a title bar
function M.label(is_included)
  return is_included and "%#ClaudeGitIncluded# GIT: INCLUDED %*" or "%#ClaudeGitOff# GIT: OFF %*"
end

-- ---------------------------------------------------------------- list

-- ~/.claude/review-skip-folders, with the same rules as claude/record_shell_changes.py
local function skip_list()
  local names, paths = {}, {}
  local content = read_file((vim.env.CLAUDE_CONFIG_DIR or vim.fn.expand "~/.claude") .. "/review-skip-folders")
  for line in vim.gsplit(content or "", "\n", { plain = true }) do
    line = vim.trim(line)
    if line ~= "" and line:sub(1, 1) ~= "#" then
      local path = vim.fs.normalize(line, { expand_env = false })
      if path:sub(1, 1) == "/" or path:find "^%a:/" then
        table.insert(paths, vim.uv.fs_realpath(path) or path)
      else
        table.insert(names, (path:gsub("/+$", "")))
      end
    end
  end
  return names, paths
end

local function line_count(text)
  local _, breaks = text:gsub("\n", "")
  return breaks + ((text == "" or text:sub(-1) == "\n") and 0 or 1)
end

local function is_text_file(path)
  local status = vim.uv.fs_lstat(path)
  return status ~= nil and status.type == "file" and status.size <= LARGEST_FILE_BYTES
end

-- One Git command for all tracked files, and one for the others
local function read_list(repo)
  local names, paths = skip_list()
  local on_windows = vim.fn.has "win32" == 1
  local function full_path(relative)
    local path = repo .. "/" .. relative
    return on_windows and (path:gsub("/", "\\")) or path -- as fs_realpath() writes it
  end
  local function is_skipped(relative)
    local folder = "/" .. (relative:match "^(.*/)" or "")
    for _, name in ipairs(names) do
      if folder:find("/" .. name .. "/", 1, true) then return true end
    end
    local file = vim.fs.normalize(repo) .. "/" .. relative
    for _, path in ipairs(paths) do
      path = vim.fs.normalize(path)
      if file == path or vim.startswith(file, path .. "/") then return true end
    end
    return false
  end

  local changes, by_name = {}, {}
  local function add(relative, change)
    change.git, change.repo, change.relative, change.path = true, repo, relative, full_path(relative)
    by_name[relative] = change
    table.insert(changes, change)
  end

  -- ":<mode> <mode> <object> <object> <status>", "<path>" for each file, then "<added>\t<removed>\t<path>"
  local options = { "--raw", "--numstat", "-z", "--no-renames", "--no-ext-diff", "--no-textconv", "--no-abbrev" }
  local output, reason = git(repo, vim.list_extend({ "diff" }, options))
  if not output then
    warn("Git: " .. reason)
    return {}
  end
  local conflicts, binary = {}, {}
  local fields = vim.split(output, "\0", { plain = true })
  local index = 1
  while fields[index] and fields[index] ~= "" do
    local mode, new_mode, object, letter = fields[index]:match "^:(%d+) (%d+) (%x+) %x+ (%a)"
    if mode then
      local relative = fields[index + 1]
      if letter == "U" then
        conflicts[relative] = true
      elseif not is_skipped(relative) and not by_name[relative] then
        local is_new = object:find "^0+$" ~= nil -- "git add --intent-to-add"
        local is_link = mode == "120000" or mode == "160000" or new_mode == "120000" or new_mode == "160000"
        if not is_link and (letter == "D" or is_text_file(repo .. "/" .. relative)) then
          add(relative, {
            status = letter == "D" and "deleted" or is_new and "new" or "changed",
            mode = not is_new and mode or nil,
            object = not is_new and object or nil,
          })
        end
      end
      index = index + 2
    else
      local added, removed, relative = fields[index]:match "^(%S+)\t(%S+)\t(.*)$"
      if added == "-" then
        binary[relative] = true
      elseif by_name[relative] then
        by_name[relative].added, by_name[relative].removed = tonumber(added), tonumber(removed)
      end
      index = index + 1
    end
  end

  -- With --exclude, Git does not go into the skipped folders at all
  local arguments = { "ls-files", "--others", "--exclude-standard", "-z" }
  for _, name in ipairs(names) do
    table.insert(arguments, "--exclude=" .. name .. "/")
  end
  for _, path in ipairs(paths) do
    local inside = vim.fs.relpath(repo, path)
    if inside and inside ~= "." then table.insert(arguments, "--exclude=/" .. inside .. "/") end
  end
  for _, relative in ipairs(vim.split(git(repo, arguments) or "", "\0", { plain = true, trimempty = true })) do
    -- A name that ends in "/" is another repository
    if relative:sub(-1) ~= "/" and is_text_file(repo .. "/" .. relative) then
      local content = read_file(repo .. "/" .. relative)
      if content and not content:find("\0", 1, true) then
        add(relative, { status = "new", added = line_count(content), removed = 0 })
      end
    end
  end

  changes = vim.tbl_filter(
    function(change) return not conflicts[change.relative] and not binary[change.relative] end,
    changes
  )
  table.sort(changes, function(first, second) return first.path < second.path end)
  return changes
end

local function with_unix_lines(text)
  text = (text or ""):gsub("\r\n", "\n")
  return (text == "" or text:sub(-1) == "\n") and text or text .. "\n"
end

function M.hunks(before, after)
  return vim.tbl_map(
    function(hunk)
      return { before = { first = hunk[1], count = hunk[2] }, after = { first = hunk[3], count = hunk[4] } }
    end,
    text_diff(with_unix_lines(before), with_unix_lines(after), { result_type = "indices" })
  )
end

-- What was accepted without staging it counts only while Git lists the file with the same staged version.
-- After a commit or "git restore", for example, it would be compared with the wrong text.
local function forget_outdated_answers(repo, changes)
  local listed = {}
  for _, change in ipairs(changes) do
    listed[change.path] = change
  end
  for path, state in pairs(answered) do
    local change = listed[path]
    local is_outdated = not change or change.object ~= state.object
    if state.accepted and vim.fs.relpath(repo, path) and is_outdated then answered[path] = nil end
  end
end

-- The files that are left to answer. Their text is not read yet, see M.load.
function M.changes(repo)
  if not cached or cached.repo ~= repo or vim.uv.now() - cached.time > LIST_IS_VALID_MS then
    local changes = read_list(repo)
    cached = { repo = repo, time = vim.uv.now(), changes = changes }
    forget_outdated_answers(repo, changes)
  end
  local changes = {}
  for _, change in ipairs(cached.changes) do
    local state = answered[change.path]
    if not state then
      table.insert(changes, change)
    elseif state.done ~= stamp_of(change.path) then
      local current = read_file(change.path)
      if current == state.shown then -- only saved again
        state.done = stamp_of(change.path)
      else
        local added, removed = 0, 0
        for _, hunk in ipairs(M.hunks(state.shown, current)) do
          added, removed = added + hunk.after.count, removed + hunk.before.count
        end
        table.insert(changes, vim.tbl_extend("force", change, { added = added, removed = removed }))
      end
    end
  end
  return changes
end

local function staged_text(change)
  if not change.object then return nil end
  -- With the line endings that the file has on disk
  return git(change.repo, { "cat-file", "--filters", "--path=" .. change.relative, change.object })
end

-- Adds the two texts: original (of the BEFORE side) and current. Returns the change.
function M.load(change)
  local state = answered[change.path]
  change.staged = staged_text(change)
  change.accepted = state and state.accepted
  change.original = state and state.shown or change.staged
  change.current = read_file(change.path)
  return change
end

-- ---------------------------------------------------------------- answers

-- For a newly opened review: what was rejected is shown again
function M.reset()
  cached = nil
  for path, state in pairs(answered) do
    local has_rejected = state.shown ~= state.accepted
    answered[path] = state.accepted
        and {
          shown = state.accepted,
          accepted = state.accepted,
          object = state.object,
          done = not has_rejected and state.done,
        }
      or nil
  end
end

function M.new_group()
  last_group = last_group + 1
  return last_group
end

local function index_entry(change)
  local output = git(change.repo, { "ls-files", "--stage", "-z", "--", change.relative }) or ""
  local mode, object = output:match "^(%d+) (%x+) 0\t"
  return mode, object
end

local function set_index_entry(change, mode, object)
  if not object then return git(change.repo, { "update-index", "--force-remove", "--", change.relative }) end
  return git(change.repo, { "update-index", "--add", "--cacheinfo", mode .. "," .. object .. "," .. change.relative })
end

-- Runs one answer and remembers how to undo it. stage() is only for "stage", and returns nil and the
-- reason when it failed.
-- options: { kind, group, line, and for answered: shown, accepted, done }
local function answer(change, options, stage)
  local state = answered[change.path]
  local step = {
    path = change.path,
    change = change,
    line = options.line or 1,
    group = options.group or M.new_group(),
    kind = options.kind,
    state = state and vim.deepcopy(state),
  }
  if stage then
    step.mode, step.object = index_entry(change)
    if step.object ~= change.object then
      warn(change.relative .. ": something else staged this file in the meantime. Open the review again.")
      return false
    end
    local ok, reason = stage()
    cached = nil
    if not ok then
      notify(("%s: could not stage: %s"):format(change.relative, reason), vim.log.levels.ERROR)
      return false
    end
    change.mode, change.object = index_entry(change)
    step.staged_object = change.object
  end
  if options.kind ~= "reject" then
    local is_all_accepted = options.accepted == (read_file(change.path) or "")
    if stage and not is_all_accepted then
      local is_left = git(change.repo, { "status", "--porcelain", "-z", "--", change.relative }) or "??"
      is_all_accepted = is_left == "" or is_left:sub(2, 2) == " "
    end
    if is_all_accepted then step.put_records_back = M.accept_records(change.path) end
  end
  -- A completely staged file needs no memory: Git does not list it until it changes again
  answered[change.path] = options.shown
    and {
      shown = options.shown,
      accepted = options.accepted,
      object = change.object,
      done = options.done and stamp_of(change.path),
    }
  table.insert(answers, step)
  return true
end

-- A whole file, also a deleted one. Returns true when it was staged.
function M.stage_file(change, group, line)
  return answer(
    change,
    { kind = "stage", group = group, line = line },
    function() return git(change.repo, { "add", "--all", "--", change.relative }) end
  )
end

-- The same without staging it
function M.accept_file(change, group)
  local text = read_file(change.path) or ""
  return answer(change, { kind = "accept", group = group, shown = text, accepted = text, done = true })
end

function M.leave_file(change, group)
  local state = answered[change.path]
  return answer(change, {
    kind = "reject",
    group = group,
    shown = read_file(change.path) or "",
    accepted = state and state.accepted,
    done = true,
  })
end

local function lines_of(text)
  local lines = {}
  for line in (text or ""):gmatch "[^\n]*\n?" do
    if line ~= "" then table.insert(lines, line) end
  end
  return lines
end

-- Copies the lines of a hunk from one text to the other. All other bytes stay the same.
-- hunk: { before = { first, count }, after = { first, count } }
local function copy_hunk(to, from, hunk)
  local lines, new_lines = lines_of(to), lines_of(from)
  local start = hunk.before.count == 0 and hunk.before.first or hunk.before.first - 1
  local result = vim.list_slice(lines, 1, start)
  vim.list_extend(result, new_lines, hunk.after.first, hunk.after.first + hunk.after.count - 1)
  vim.list_extend(result, lines, start + hunk.before.count + 1)
  local line_break = from:find("\r\n", 1, true) and "\r\n" or "\n"
  for index = 1, #result - 1 do -- a last line without a line break can now be in the middle
    if result[index]:sub(-1) ~= "\n" then result[index] = result[index] .. line_break end
  end
  return table.concat(result)
end

-- The same hunk in another text, which does not have all answered changes of "original". Its lines on the
-- AFTER side are the same. Returns nil when it is one hunk there with an answered change next to it.
local function hunk_in(text, change, hunk)
  if text == change.original then return hunk end
  for _, found in ipairs(M.hunks(text, change.current)) do
    if vim.deep_equal(found.after, hunk.after) then return found end
  end
end

-- One change of a loaded file. kind is "stage", "accept" or "reject". Staging the last one of a file where
-- all others are staged stages the file itself, so that the permissions and the end of the file are right
-- too. Returns true when it was answered.
function M.answer_hunk(change, hunk, kind, is_last)
  if read_file(change.path) ~= change.current then
    warn(change.relative .. ": the file changed in the meantime. Open the review again.")
    return false
  end
  local shown = is_last and change.current or copy_hunk(change.original or "", change.current, hunk)
  local accepted = change.accepted
  if kind == "accept" or (kind == "stage" and accepted) then
    local text = accepted or change.staged
    local found = hunk_in(text, change, hunk)
    if found then
      accepted = text == change.original and shown or copy_hunk(text or "", change.current, found)
    elseif kind == "accept" then
      warn "This change is too close to a denied one to accept it alone. Undo that, or accept the whole file."
      return false
    end
  end
  local options =
    { kind = kind, line = math.max(hunk.after.first, 1), shown = shown, accepted = accepted, done = is_last }
  local ok
  if kind ~= "stage" then
    ok = answer(change, options)
  elseif is_last and change.staged == change.original then
    ok = M.stage_file(change, nil, options.line)
  else
    local staged_hunk = hunk_in(change.staged, change, hunk)
    if not staged_hunk then
      warn "This change is too close to one that is not staged. Undo that, or stage the whole file."
      return false
    end
    local staged = copy_hunk(change.staged or "", change.current, staged_hunk)
    ok = answer(change, options, function()
      -- With --path, Git applies the line ending rules of the repository, as "git add" does
      local object, reason = git(change.repo, { "hash-object", "-w", "--path=" .. change.relative, "--stdin" }, staged)
      if not object then return nil, reason end
      local status = vim.uv.fs_stat(change.path)
      local is_executable = status and math.floor(status.mode / 64) % 2 == 1
      return set_index_entry(change, change.mode or is_executable and "100755" or "100644", vim.trim(object))
    end)
    if ok then change.staged = staged end
  end
  if ok then
    change.original, change.accepted = shown, accepted
  end
  return ok
end

-- ---------------------------------------------------------------- undo

local function undo_step(step)
  if step.kind == "stage" then
    local _, object = index_entry(step.change)
    if object ~= step.staged_object then return false, "something else staged this file after it" end
    local ok, reason = set_index_entry(step.change, step.mode, step.object)
    if not ok then return false, reason end
  end
  if step.put_records_back then step.put_records_back() end
  answered[step.path] = step.state
  return true
end

-- Takes back the last answer, or all files of the last "all". Returns the undone steps, or nil.
function M.undo()
  local last = answers[#answers]
  if not last then
    notify "Nothing to undo"
    return nil
  end
  local undone = {}
  while answers[#answers] and answers[#answers].group == last.group do
    local step = table.remove(answers)
    local ok, reason = undo_step(step)
    if ok then
      table.insert(undone, step)
    else
      warn(("%s: cannot undo: %s"):format(step.change.relative, reason))
    end
  end
  cached = nil
  if #undone == 0 then return nil end
  local what = #undone == 1 and undone[1].change.relative or #undone .. " files"
  notify(("Undid: %s %s"):format(last.kind == "reject" and "deny" or last.kind, what))
  return undone
end

return M
