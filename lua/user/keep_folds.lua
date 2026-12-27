-- Keeps closed folds closed when conform.nvim formats a file, with a key or on save, and when Neovim restarts.
--
-- Formatting: nvim-ufo opens each fold whose lines are replaced, and a formatter replaces many lines. So this notes the closed folds
-- just before the formatted text is put in, finds the same code in the new text, and closes the folds there. The code is
-- compared word by word, because a formatter moves words to other lines but hardly changes them.

--
-- Restart: the session (lua/resession/extensions/folds.lua) keeps the closed folds of its files, each with the text of
-- its first line. So they are found again when lines were added or removed in the meantime.

local M = {}

local text_diff = vim.text and vim.text.diff or vim.diff

-- All words and signs of the text, without those that formatters add and remove: quotes, commas, brackets, semicolons.
-- Returns them as text with one on each line, the line number of each, and the index of the first one of each line (or
-- of the next line that has one).
local function words_of(lines)
  local words, line_of_word, first_word = {}, {}, {}
  for number, line in ipairs(lines) do
    first_word[number] = #words + 1
    for word in line:gmatch "[%w_\128-\255]+" do
      words[#words + 1] = word
      line_of_word[#words] = number
    end
    -- After the words of the line, as their exact place does not matter
    for sign in line:gmatch "[^%w_%s\128-\255'\"`,;()%[%]{}\\]" do
      words[#words + 1] = sign
      line_of_word[#words] = number
    end
  end
  first_word[#lines + 1] = #words + 1
  return table.concat(words, "\n") .. "\n", line_of_word, first_word
end

-- Returns a function that finds the new line of a word of the old text
local function line_finder(old_text, new_text, new_line_of_word)
  local hunks = text_diff(old_text, new_text, { result_type = "indices" })
  return function(word)
    local low, high, shift = 1, #hunks, 0
    while low <= high do
      local middle = math.floor((low + high) / 2)
      local old_first, old_count, new_first, new_count = unpack(hunks[middle])
      if old_count == 0 then old_first = old_first + 1 end -- it is the word before the gap
      if new_count == 0 then new_first = new_first + 1 end
      if word < old_first then
        high = middle - 1
      elseif word < old_first + old_count then
        return new_line_of_word[math.min(
          new_first + math.min(word - old_first, math.max(new_count - 1, 0)),
          #new_line_of_word
        )]
      else
        shift = new_first + new_count - old_first - old_count
        low = middle + 1
      end
    end
    return new_line_of_word[math.min(word + shift, #new_line_of_word)]
  end
end

-- The new fold for the code that starts at the row first (from 0), and ends between two rows, because lines with only
-- brackets have no words. A function whose parameters now fit on one line, or no longer do, has other folds than before
-- (lua/user/folding.lua). So the end decides, and then the nearest start.
local function matching_fold(ranges_by_end, first, earliest_last, latest_last)
  local best, best_distance
  for end_row = latest_last, earliest_last, -1 do
    for _, range in ipairs(ranges_by_end[end_row] or {}) do
      local distance = math.abs(range.startLine - first)
      if range.startLine >= first - 1 and (not best or distance < best_distance) then
        best, best_distance = range, distance
      end
    end
  end
  return best
end

local function folds_of(bufnr)
  local ok, ranges = pcall(require("user.folding").get_folds, bufnr)
  if ok then return ranges end
  ok, ranges = pcall(function() return require("ufo.provider.indent").getFolds(bufnr) end)
  return ok and ranges or {}
end

-- The windows of the file with closed folds, and these folds as { [first row] = last row }, also those inside another one
local function closed_folds(bufnr)
  local manager = package.loaded["ufo.fold.manager"]
  local fold_buffer = manager and manager:get(bufnr)
  if not fold_buffer then return nil end
  local by_window = {}
  for _, window in ipairs(vim.fn.win_findbuf(bufnr)) do
    if vim.wo[window].foldmethod == "manual" and vim.wo[window].foldenable then
      local folds = manager:getRowPairs(window)
      if next(folds) then by_window[window] = folds end
    end
  end
  return next(by_window) and by_window or nil, fold_buffer
end

-- Makes the folds of the file again, with these ones closed. by_window: { [window] = { [first row] = last row } }
local function show_folds(bufnr, fold_buffer, ranges, by_window)
  local driver = require "ufo.fold.driver"
  fold_buffer:resetFoldedLines(true)
  fold_buffer.foldRanges, fold_buffer.version = ranges, fold_buffer:changedtick()
  for window, closed in pairs(by_window) do
    for first, last in pairs(closed) do
      fold_buffer:closeFold(first + 1, last + 1) -- nvim-ufo makes the folds again soon after this
    end
    if vim.api.nvim_win_is_valid(window) and vim.api.nvim_win_get_buf(window) == bufnr then
      driver:createFolds(window, ranges, closed)
    end
  end
end

---------------------------------------------------------------- formatting

local function close_again(bufnr, fold_buffer, by_window, old_lines)
  local new_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local old_text, old_line_of_word, old_first_word = words_of(old_lines)
  local old_word_count = #old_line_of_word
  local new_text, new_line_of_word = words_of(new_lines)
  if #new_line_of_word == 0 then return end
  local new_line = line_finder(old_text, new_text, new_line_of_word)

  local ranges, ranges_by_end = folds_of(bufnr), {}
  if #ranges == 0 then return end
  for _, range in ipairs(ranges) do
    ranges_by_end[range.endLine] = ranges_by_end[range.endLine] or {}
    table.insert(ranges_by_end[range.endLine], range)
  end

  local new_by_window = {}
  for window, folds in pairs(by_window) do
    local closed = {}
    for first, last in pairs(folds) do
      local last_word = math.max(old_first_word[last + 2] - 1, 1)
      local new_first, new_last = new_line(old_first_word[first + 1]), new_line(last_word)
      local latest_last = math.max(new_line(last_word + 1) - 1, new_last)
      if last_word >= old_word_count then latest_last = #new_lines end
      local fold = latest_last > new_first
        and matching_fold(ranges_by_end, new_first - 1, new_last - 1, latest_last - 1)
      if fold then closed[fold.startLine] = math.max(closed[fold.startLine] or 0, fold.endLine) end
    end
    new_by_window[window] = closed
  end
  show_folds(bufnr, fold_buffer, ranges, new_by_window)
end

local function wrap_conform()
  local runner = require "conform.runner"
  local apply_format = runner.apply_format
  runner.apply_format = function(bufnr, original_lines, new_lines, range, only_apply_range, dry_run, ...)
    if bufnr == 0 then bufnr = vim.api.nvim_get_current_buf() end
    local found, by_window, fold_buffer = false, nil, nil
    if not dry_run and vim.api.nvim_buf_is_valid(bufnr) then
      found, by_window, fold_buffer = pcall(closed_folds, bufnr)
    end
    if not (found and by_window) then
      return apply_format(bufnr, original_lines, new_lines, range, only_apply_range, dry_run, ...)
    end
    local old_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
    local has_changed = apply_format(bufnr, original_lines, new_lines, range, only_apply_range, dry_run, ...)
    if has_changed then
      -- The formatting itself worked, so a problem here must not look like an error of the formatter
      local ok, reason = pcall(close_again, bufnr, fold_buffer, by_window, old_lines)
      if not ok then vim.notify("Could not close the folds again: " .. reason, vim.log.levels.WARN) end
    end
    return has_changed
  end
end

function M.setup_formatting() wrap_conform() end

---------------------------------------------------------------- restart

-- By path: the closed folds as { first row, last row, text of the first line }
local hidden = {} -- of files that are open but in no window, where Neovim does not tell them
local waiting = {} -- from the session, for files that were not shown yet

local function path_of(bufnr) return vim.api.nvim_buf_get_name(bufnr) end

local function folds_in(window, bufnr)
  local manager = package.loaded["ufo.fold.manager"]
  local is_folded = manager
    and manager:get(bufnr)
    and vim.wo[window].foldmethod == "manual"
    and vim.wo[window].foldenable
  local folds = {}
  for first, last in pairs(is_folded and manager:getRowPairs(window) or {}) do
    local text = vim.api.nvim_buf_get_lines(bufnr, first, first + 1, false)[1]
    table.insert(folds, { first, last, text })
  end
  return folds
end

-- For the session: the folds of all its files
function M.save()
  local by_path = {}
  for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
    local path = path_of(bufnr)
    if path ~= "" and vim.bo[bufnr].buflisted then
      local folds = waiting[path]
      if not folds then
        local window = vim.fn.win_findbuf(bufnr)[1]
        folds = window and folds_in(window, bufnr) or hidden[path]
      end
      if folds and #folds > 0 then by_path[path] = folds end
    end
  end
  return by_path
end

local function close_saved(bufnr, fold_buffer, saved)
  local ranges, ranges_by_start, rows_by_text = folds_of(bufnr), {}, {}
  if #ranges == 0 then return end
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  for _, range in ipairs(ranges) do
    local start = range.startLine
    if not ranges_by_start[start] then
      ranges_by_start[start] = {}
      local text = lines[start + 1]
      rows_by_text[text] = rows_by_text[text] or {}
      table.insert(rows_by_text[text], start)
    end
    table.insert(ranges_by_start[start], range)
  end

  local closed, shift = {}, 0
  table.sort(saved, function(first, second) return first[1] < second[1] end)
  for _, fold in ipairs(saved) do
    local first, last, text = unpack(fold)
    -- The same line nearest to where it should be. Lines that were added above moved the folds before this one as well.
    local row
    for _, candidate in ipairs(rows_by_text[text] or {}) do
      if not row or math.abs(candidate - first - shift) < math.abs(row - first - shift) then row = candidate end
    end
    if row then
      shift = row - first
      local best
      for _, range in ipairs(ranges_by_start[row]) do
        local difference = math.abs(range.endLine - last - shift)
        if not best or difference < math.abs(best - last - shift) then best = range.endLine end
      end
      closed[row] = best
    end
  end
  local by_window = {}
  for _, window in ipairs(vim.fn.win_findbuf(bufnr)) do
    if not vim.wo[window].diff then by_window[window] = closed end
  end
  show_folds(bufnr, fold_buffer, ranges, by_window)
end

-- nvim-ufo and treesitter start a moment after the file is shown
local function close_when_ready(bufnr, tries)
  local path = vim.api.nvim_buf_is_valid(bufnr) and path_of(bufnr) or ""
  if not waiting[path] or tries == 0 then return end
  local manager = package.loaded["ufo.fold.manager"]
  local fold_buffer = manager and manager:get(bufnr)
  if #vim.fn.win_findbuf(bufnr) == 0 then return end -- the next time that it is shown
  if not fold_buffer or not fold_buffer.scanned or vim.api.nvim_get_mode().mode ~= "n" then
    vim.defer_fn(function() close_when_ready(bufnr, tries - 1) end, 50)
    return
  end
  local saved = waiting[path]
  waiting[path] = nil
  local ok, reason = pcall(close_saved, bufnr, fold_buffer, saved)
  if not ok then vim.notify("Could not close the folds of the last time: " .. reason, vim.log.levels.WARN) end
end

-- From the session, after its files were opened
function M.restore(by_path)
  waiting = by_path or {}
  for _, window in ipairs(vim.api.nvim_list_wins()) do
    close_when_ready(vim.api.nvim_win_get_buf(window), 200)
  end
end

function M.setup_session()
  local group = vim.api.nvim_create_augroup("user_keep_folds", { clear = true })
  vim.api.nvim_create_autocmd("BufWinLeave", {
    group = group,
    -- Only looks at the current window: while a window closes, win_findbuf() can crash Neovim 0.13
    callback = function(event)
      if vim.bo[event.buf].buftype ~= "" or vim.api.nvim_get_current_buf() ~= event.buf then return end
      local ok, folds = pcall(folds_in, vim.api.nvim_get_current_win(), event.buf)
      if ok then hidden[path_of(event.buf)] = folds end
    end,
  })
  vim.api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    callback = vim.schedule_wrap(function(event) close_when_ready(event.buf, 200) end),
  })
end

return M
