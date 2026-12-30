-- Accept or reject the changes of one diff one by one, and jump between them.
--
-- A "view" is one side-by-side diff, either an edit that Claude proposes or a file of the review
-- list (both are set up in claude_review.lua):
--   path                           the file
--   before_window, before_buffer   the original text
--   after_window, after_buffer     the text with the changes
--   may_change()        optional: returns false when nothing may be changed now
--   before_answer(accept, line)  optional: runs before a change is accepted or rejected
--   undo()              optional: takes back the last answer
--   before_accept()     optional: runs before the BEFORE side is changed
--   accepted(lines)     optional: runs after it, with the new text of the BEFORE side
--   reject()            optional: handles a rejection itself when it returns true
--   rejected()          optional: runs after a change was put back on the AFTER side
--   finish()            runs when no changes are left
--   answer(change, kind, is_last)  optional, for Git changes: replaces the steps above. kind is "accept",
--                       "stage" (accept and stage) or "reject". It gives the answer itself, and
--                       returns "change" when that worked, "file" when it was for the whole file, or nil.
--                       The change then disappears from the diff, also a rejected one.
--   open_other_file(direction, start_at_end)  optional: opens the next (1) or previous (-1)
--                       file at its first or last change, returns false when there is none
--   kind                optional: "plan", else it is a review. For what each starts with (M.rendered in claude_inline_view.lua)
--   show_inline_title(window)  optional: sets the title of the line by line window
--
-- Accepting a change copies it to the BEFORE side and rejecting it copies the original to the
-- AFTER side. In both cases the two sides become equal there, so the change disappears.

local M = {}

local inline_view = require "user.claude_inline_view"

local views = {} -- by the window of the AFTER side
local text_diff = vim.text and vim.text.diff or vim.diff

local function notify(message) vim.notify(message, vim.log.levels.INFO, { title = "Claude changes" }) end

local function lines_of(bufnr) return vim.api.nvim_buf_get_lines(bufnr, 0, -1, false) end

local function view_of_current_window()
  local window = vim.api.nvim_get_current_win()
  for _, view in pairs(views) do
    if view.before_window == window or view.after_window == window or view.inline_window == window then return view end
  end
end

-- The file that is compared in this window. In the list of files it is the one under the cursor, and in a floating window
-- over a diff, such as the help, the one of that diff.
function M.path()
  local view = view_of_current_window()
  if view then return view.path end
  local path = require("user.claude_sidebar").path()
  if path or vim.api.nvim_win_get_config(0).relative == "" then return path end
  local tab = vim.api.nvim_get_current_tabpage()
  for window, other in pairs(views) do
    if vim.api.nvim_win_is_valid(window) and vim.api.nvim_win_get_tabpage(window) == tab then return other.path end
  end
end

-- Each change as its first line and number of lines on both sides. With 0 lines on a side, the
-- first line is the one before the gap.
local function changes_of(view)
  local before = table.concat(lines_of(view.before_buffer), "\n") .. "\n"
  local after = table.concat(lines_of(view.after_buffer), "\n") .. "\n"
  return vim.tbl_map(
    function(hunk)
      return { before = { first = hunk[1], count = hunk[2] }, after = { first = hunk[3], count = hunk[4] } }
    end,
    text_diff(before, after, { result_type = "indices" })
  )
end

local function first_line(part) return math.max(part.first, 1) end
local function last_line(part) return math.max(part.first + math.max(part.count, 1) - 1, 1) end

local function side_of_current_window(view)
  return vim.api.nvim_get_current_win() == view.before_window and "before" or "after"
end

local function go_to(view, change)
  local side = side_of_current_window(view)
  vim.api.nvim_win_set_cursor(0, { first_line(change[side]), 0 })
  vim.cmd "normal! zvzz"
  inline_view.show_lines_above_top(view)
end

local function replace_lines(bufnr, part, new_lines)
  local start = part.count == 0 and part.first or part.first - 1
  vim.api.nvim_buf_set_lines(bufnr, start, start + part.count, false, new_lines)
end

local function text_of(bufnr, part)
  if part.count == 0 then return {} end
  return vim.api.nvim_buf_get_lines(bufnr, part.first - 1, part.first - 1 + part.count, false)
end

-- The change under the cursor. Without one, moves to the nearest and returns nil.
local function change_under_cursor(view)
  local side = side_of_current_window(view)
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local changes = changes_of(view)
  for _, change in ipairs(changes) do
    if cursor_line >= first_line(change[side]) and cursor_line <= last_line(change[side]) then
      return change, #changes
    end
  end
  for index, change in ipairs(changes) do
    if first_line(change[side]) > cursor_line or index == #changes then
      go_to(view, change)
      notify "The cursor was not on a change. Moved to the nearest one."
      return nil
    end
  end
end

-- What is under the cursor, to tell Claude about it: { path, first, last, removed }. The lines are those
-- of the file as it is now, and removed is the text that they replaced. In a diff it is the whole
-- change under the cursor, or else the line. With first and last it is those lines of the window.
-- Returns nil in a window without a file.
function M.reference(first, last)
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local view = view_of_current_window()
  if not view then
    local name = vim.api.nvim_buf_get_name(0)
    if vim.bo.buftype ~= "" or name == "" then return nil end
    return { path = name, first = first or cursor_line, last = last or cursor_line }
  end

  local is_selection = first ~= nil
  first, last = first or cursor_line, last or cursor_line
  local side = side_of_current_window(view)
  local touched, offset = {}, 0 -- offset: how far the lines after the last change above are moved
  for _, change in ipairs(changes_of(view)) do
    local part = change[side]
    if part.count > 0 or side == "after" then
      if first_line(part) <= last and last_line(part) >= first then table.insert(touched, change) end
    end
    if part.first + part.count <= first and part.first < first then
      offset = offset + change.after.count - change.before.count
    end
  end

  if #touched == 0 or (is_selection and side == "after") then
    if side == "before" then
      first, last = first + offset, last + offset
    end
    return { path = view.path, first = math.max(first, 1), last = math.max(last, 1) }
  end

  local reference = { path = view.path }
  local first_change, last_change = touched[1], touched[#touched]
  reference.first, reference.last = first_line(first_change.after), last_line(last_change.after)
  if is_selection then -- on the BEFORE side, with unchanged lines around the change
    reference.first = math.max(reference.first - math.max(first_line(first_change.before) - first, 0), 1)
    reference.last = reference.last + math.max(last - last_line(last_change.before), 0)
    reference.removed = vim.api.nvim_buf_get_lines(view.before_buffer, first - 1, last, false)
  elseif side == "before" or first_change.after.count == 0 then
    reference.removed = text_of(view.before_buffer, first_change.before)
  end
  return reference
end

-- After a change is gone: goes to the next one, or from the end back to the first
local function go_to_remaining_change(view)
  local side = side_of_current_window(view)
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local changes = changes_of(view)
  if #changes == 0 then
    view.finish()
    return
  end
  vim.cmd.diffupdate()
  inline_view.draw(view, changes)
  for _, change in ipairs(changes) do
    if first_line(change[side]) >= cursor_line then
      go_to(view, change)
      return
    end
  end
  go_to(view, changes[1])
end

-- kind: "accept", "stage" or "reject"
local function answer_change(kind)
  local view = view_of_current_window()
  if not view then
    notify "Open a diff first"
    return
  end
  if kind == "stage" and not view.answer then
    notify "s stages Git changes, which are not included. a accepts the change."
    return
  end
  if view.may_change and not view.may_change() then return end
  local change, change_count = change_under_cursor(view)
  if not change then return end

  if view.answer then
    local answered = view.answer(change, kind, change_count == 1)
    if answered == "file" then
      view.finish()
    elseif answered then
      vim.bo[view.before_buffer].modifiable = true
      replace_lines(view.before_buffer, change.before, text_of(view.after_buffer, change.after))
      vim.bo[view.before_buffer].modifiable = false
      go_to_remaining_change(view)
    end
    return
  end

  local accept = kind == "accept"
  local function before_answer()
    if view.before_answer then view.before_answer(accept, first_line(change.after)) end
  end

  if accept then
    before_answer()
    if change_count == 1 then -- the last one: the AFTER side is exactly what was accepted
      view.finish()
      return
    end
    if view.before_accept then view.before_accept() end
    vim.bo[view.before_buffer].modifiable = true
    replace_lines(view.before_buffer, change.before, text_of(view.after_buffer, change.after))
    vim.bo[view.before_buffer].modifiable = false
    if view.accepted then view.accepted(lines_of(view.before_buffer)) end
  else
    if view.reject and view.reject() then return end
    before_answer()
    replace_lines(view.after_buffer, change.after, text_of(view.before_buffer, change.before))
    if view.rejected then view.rejected() end
  end
  go_to_remaining_change(view)
end

function M.accept_change() answer_change "accept" end
function M.stage_change() answer_change "stage" end
function M.reject_change() answer_change "reject" end

inline_view.follow_wrap(view_of_current_window, changes_of)

-- direction: 1 for the next change, -1 for the previous one
function M.jump(direction)
  local view = view_of_current_window()
  if not view then return end
  local side = side_of_current_window(view)
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local target
  for _, change in ipairs(changes_of(view)) do
    local line = first_line(change[side])
    if direction > 0 and line > cursor_line then
      target = change
      break
    end
    if direction < 0 and line < cursor_line then target = change end
  end
  if target then
    go_to(view, target)
  elseif not (view.open_other_file and view.open_other_file(direction, direction < 0)) then
    notify(direction > 0 and "This is the last change" or "This is the first change")
  end
end

-- direction: 1 for the next file, -1 for the previous one. Starts at its first change.
function M.jump_to_file(direction)
  local view = view_of_current_window()
  if not view then return end
  if not (view.open_other_file and view.open_other_file(direction, false)) then
    notify(direction > 0 and "This is the last file" or "This is the first file")
  end
end

function M.go_to_first_change(view)
  local change = changes_of(view)[1]
  if change then go_to(view, change) end
end

function M.go_to_last_change(view)
  local changes = changes_of(view)
  if #changes > 0 then go_to(view, changes[#changes]) end
end

-- After an answer at this line was undone
function M.go_to_change_at(view, line)
  local changes = changes_of(view)
  for _, change in ipairs(changes) do
    if last_line(change.after) >= line then
      go_to(view, change)
      return
    end
  end
  M.go_to_last_change(view)
end

-- Takes back the last answer. Edits by the user that are not saved yet are undone first, as usual.
function M.undo()
  local view = view_of_current_window()
  if view and view.undo and not vim.bo[view.after_buffer].modified then
    view.undo()
  else
    vim.cmd "normal! u"
  end
end

-- Side by side or line by line, for this diff and the next ones
function M.toggle_layout()
  local view = view_of_current_window()
  if not view then
    notify "Open a diff first"
    return
  end
  inline_view.line_by_line = not inline_view.is_open(view)
  if inline_view.line_by_line then
    inline_view.open(view, changes_of)
  else
    inline_view.close(view)
    inline_view.apply_folds(view, changes_of(view))
    vim.cmd "normal! zvzz"
  end
end

-- Hide or show the unchanged lines, in this diff and the next ones
function M.toggle_fold()
  local view = view_of_current_window()
  if not view then return end
  inline_view.fold = not inline_view.fold
  inline_view.apply_folds(view, changes_of(view))
  vim.cmd "normal! zz"
end

function M.toggle_rendering()
  local view = view_of_current_window()
  if not view then return end
  if not inline_view.is_markdown(view) then return notify "This is not a Markdown file" end
  local kind = view.kind or "review"
  inline_view.rendered[kind] = not inline_view.rendered[kind]
  inline_view.apply_rendering(view, changes_of(view))
  inline_view.show_lines_above_top(view)
end

-- The line by line window floats, so Neovim finds no window on its right. Side by side, the usual
-- window movement reaches the list from the right side.
local function focus_list_from_inline()
  local view = view_of_current_window()
  local is_inline = view and view.inline_window == vim.api.nvim_get_current_win()
  return is_inline and require("user.claude_sidebar").focus()
end

function M.move_right()
  if not focus_list_from_inline() then vim.cmd "wincmd l" end
end

-- For Shift+Tab, which otherwise goes to a side below the line by line window, and from there back to it
function M.next_window()
  if not focus_list_from_inline() then vim.cmd "wincmd w" end
end

-- Closes the review. An edit that Claude proposes stays open, because Claude waits for the answer.
function M.close()
  local view = view_of_current_window()
  if view and view.close then
    view.close()
  elseif view then
    notify "Claude waits for your answer: a accepts a change, d denies it"
  end
end

local show_keys

-- Single keys that only work inside a diff view. M.detach removes them again.
local view_keys = {
  n = { function() M.jump(1) end, "Next change" },
  b = { function() M.jump(-1) end, "Previous change" },
  N = { function() M.jump_to_file(1) end, "Next file" },
  B = { function() M.jump_to_file(-1) end, "Previous file" },
  a = { M.accept_change, "Accept this change" },
  s = { M.stage_change, "Stage and accept this change" },
  d = { M.reject_change, "Deny this change" },
  r = { M.reject_change, "Reject this change, the same as d" },
  u = { M.undo, "Undo the last answer" },
  q = { M.close, "Close the review" },
  t = { M.toggle_layout, "Toggle side by side / line by line" },
  f = { M.toggle_fold, "Fold or unfold unchanged lines" },
  m = { M.toggle_rendering, "Rendered Markdown / plain text" },
  ["?"] = { function() show_keys() end, "Show the keys" },
  ["<C-l>"] = { M.move_right, "Window on the right, or the list of files" },
  ["<S-Tab>"] = { M.next_window, "Next window, or the list of files" },
}

show_keys = function()
  local view = view_of_current_window()
  if not view then return end
  local function described(keys)
    return vim.tbl_map(function(key) return { { key }, view_keys[key][2] } end, keys)
  end
  local window = vim.api.nvim_get_current_win()
  require("user.panels").set_colors()
  require("user.panels").show_keys({}, {
    { "This change", described(view.answer and { "a", "s", "d", "r", "u" } or { "a", "d", "r", "u" }) },
    { "Go to", described { "n", "b", "N", "B" } },
    { "View", described { "t", "f", "m", "q" } },
  }, function()
    if vim.api.nvim_win_is_valid(window) then vim.api.nvim_set_current_win(window) end
  end)
end

function M.map_keys(bufnr)
  for key, mapping in pairs(view_keys) do
    vim.keymap.set("n", key, mapping[1], { buffer = bufnr, nowait = true, desc = mapping[2] })
  end
end

M.apply_wrap = inline_view.apply_wrap

function M.attach(view)
  views[view.after_window] = view
  M.map_keys(view.before_buffer)
  M.map_keys(view.after_buffer)
  inline_view.color_sides(view)
  inline_view.apply_wrap(view)
  if inline_view.line_by_line then
    inline_view.open(view, changes_of)
  else
    inline_view.apply_rendering(view, changes_of(view))
    inline_view.apply_folds(view, changes_of(view))
  end
end

function M.detach(view)
  views[view.after_window] = nil
  inline_view.close(view)
  inline_view.remove_side_colors(view)
  inline_view.stop_wrap(view)
  inline_view.stop_rendering(view)
  for _, bufnr in ipairs { view.before_buffer, view.after_buffer, view.file_buffer } do
    if vim.api.nvim_buf_is_valid(bufnr) then
      for key in pairs(view_keys) do
        pcall(vim.keymap.del, "n", key, { buffer = bufnr })
      end
    end
  end
end

return M
