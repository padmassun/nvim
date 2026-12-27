-- Colors and the line by line mode of the Claude diffs (see claude_diff_view.lua for the "views").
--
-- Line by line: one window lies over the two sides of the diff. It shows the AFTER side in green,
-- with the removed lines in red above it. The two sides stay open below it, because
-- claudecode.nvim needs them. The removed lines are only drawn: they are not part of the text.

local M = {}

local text_diff = vim.text and vim.text.diff or vim.diff

-- The marks of the line by line window
local marks = vim.api.nvim_create_namespace "user_claude_inline_diff"

-- Highlights that replace the normal diff colors, only in the windows of a Claude diff
local before_colors = vim.api.nvim_create_namespace "user_claude_before_colors"
local after_colors = vim.api.nvim_create_namespace "user_claude_after_colors"

-- Both are also used for the next diffs, until Neovim is closed
M.line_by_line = true
M.wrap = true -- follows :set wrap inside a diff
M.fold = false -- f inside a diff hides the unchanged lines, except those around a change

-- m inside a diff shows Markdown as rendered text. A plan is for reading, so it starts that way. A review starts as plain
-- text, because it is about every character. By view.kind.
M.rendered = { review = false, plan = true }

local CONTEXT_LINES = 3

local wrap_outside_diffs -- to put back in a window that stays open after its diff
local is_applying_wrap = false

local function set_colors()
  local removed_line = { bg = "#54161f" }
  local removed_text = { bg = "#c4283a", fg = "#ffffff", bold = true }
  local added_line = { bg = "#123f22" }
  local added_text = { bg = "#1c8a3f", fg = "#ffffff", bold = true }

  vim.api.nvim_set_hl(0, "ClaudeRemovedLine", removed_line)
  vim.api.nvim_set_hl(0, "ClaudeRemovedText", removed_text)
  vim.api.nvim_set_hl(0, "ClaudeAddedLine", added_line)
  vim.api.nvim_set_hl(0, "ClaudeAddedText", added_text)

  -- Side by side: everything that differs is red on the left and green on the right. Where a side has no lines, it
  -- shows the stripes of the theme.
  local function set_side_colors(namespace, line, text)
    vim.api.nvim_set_hl(namespace, "DiffAdd", line)
    vim.api.nvim_set_hl(namespace, "DiffChange", line)
    vim.api.nvim_set_hl(namespace, "DiffText", text)
    vim.api.nvim_set_hl(namespace, "DiffTextAdd", text)
  end
  set_side_colors(before_colors, removed_line, removed_text)
  set_side_colors(after_colors, added_line, added_text)
end

set_colors()
vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("user_claude_diff_colors", { clear = true }),
  callback = set_colors,
})

function M.color_sides(view)
  vim.api.nvim_win_set_hl_ns(view.before_window, before_colors)
  vim.api.nvim_win_set_hl_ns(view.after_window, after_colors)
end

function M.remove_side_colors(view)
  for _, window in ipairs { view.before_window, view.after_window } do
    if vim.api.nvim_win_is_valid(window) then vim.api.nvim_win_set_hl_ns(window, 0) end
  end
end

-- Neovim turns wrapping off in each window that starts to show a diff, so it has to be set again
function M.apply_wrap(view)
  if wrap_outside_diffs == nil then wrap_outside_diffs = vim.go.wrap end
  is_applying_wrap = true
  for _, window in pairs { view.before_window, view.after_window, view.inline_window } do
    if vim.api.nvim_win_is_valid(window) then
      vim.api.nvim_set_option_value("wrap", M.wrap, { win = window, scope = "local" })
    end
  end
  is_applying_wrap = false
end

function M.stop_wrap(view)
  if not M.wrap or not vim.api.nvim_win_is_valid(view.before_window) then return end
  is_applying_wrap = true
  vim.api.nvim_set_option_value("wrap", wrap_outside_diffs, { win = view.before_window, scope = "local" })
  is_applying_wrap = false
end

-- view_of_current_window() finds the diff in which the user changed the option
function M.follow_wrap(view_of_current_window, changes_of)
  vim.api.nvim_create_autocmd("OptionSet", {
    group = vim.api.nvim_create_augroup("user_claude_diff_wrap", { clear = true }),
    pattern = "wrap",
    callback = function()
      local view = not is_applying_wrap and view_of_current_window()
      if not view then return end
      M.wrap = vim.wo.wrap
      M.apply_wrap(view)
      M.draw(view, changes_of(view))
    end,
  })
end

function M.is_open(view) return view.inline_window ~= nil and vim.api.nvim_win_is_valid(view.inline_window) end

-- The part that differs between two versions of a line, as its first byte (from 0) and the byte after
-- its last one, for both versions
local function differing_part(before, after)
  local shortest = math.min(#before, #after)
  local start = 0
  while start < shortest and before:byte(start + 1) == after:byte(start + 1) do
    start = start + 1
  end
  local same_at_end = 0
  while same_at_end < shortest - start and before:byte(#before - same_at_end) == after:byte(#after - same_at_end) do
    same_at_end = same_at_end + 1
  end

  -- Never cut a character of several bytes in half
  local function is_inside_character(line, offset)
    local byte = line:byte(offset + 1)
    return byte ~= nil and byte >= 0x80 and byte < 0xC0
  end
  while start > 0 and (is_inside_character(before, start) or is_inside_character(after, start)) do
    start = start - 1
  end
  while same_at_end > 0 and is_inside_character(before, #before - same_at_end) do
    same_at_end = same_at_end - 1
  end
  return start, #before - same_at_end, #after - same_at_end
end

-- Changed lines with their other version: the differing part by line number, for both sides
local function differing_parts(before_lines, after_lines)
  local before_parts, after_parts = {}, {}
  local hunks = text_diff(
    table.concat(before_lines, "\n") .. "\n",
    table.concat(after_lines, "\n") .. "\n",
    { result_type = "indices", linematch = 60 }
  )
  for _, hunk in ipairs(hunks) do
    local before_first, before_count, after_first, after_count = unpack(hunk)
    if before_count == after_count then
      for offset = 0, before_count - 1 do
        local before_number, after_number = before_first + offset, after_first + offset
        local start, before_end, after_end = differing_part(before_lines[before_number], after_lines[after_number])
        before_parts[before_number] = { start, before_end }
        after_parts[after_number] = { start, after_end }
      end
    end
  end
  return before_parts, after_parts
end

-- Neovim does not wrap drawn lines, so this divides the pieces of one line over rows of this width.
-- Like Neovim, it starts a new row after a space where possible, so that both versions line up.
local function wrap_pieces(pieces, width)
  local characters = {}
  for _, piece in ipairs(pieces) do
    for _, text in ipairs(vim.fn.split(piece[1], "\\zs")) do
      table.insert(characters, { text = text, highlight = piece[2], width = vim.fn.strdisplaywidth(text) })
    end
  end

  local rows, first = {}, 1
  repeat
    local last, column, last_space = first - 1, 0, nil
    while characters[last + 1] and column + characters[last + 1].width <= width do
      last = last + 1
      column = column + characters[last].width
      if characters[last].text == " " then last_space = last end
    end
    if characters[last + 1] and last_space then last = last_space end

    local row, row_width = {}, 0
    for index = first, last do
      table.insert(row, { characters[index].text, characters[index].highlight })
      row_width = row_width + characters[index].width
    end
    table.insert(row, { (" "):rep(width - row_width), "ClaudeRemovedLine" })
    table.insert(rows, row)
    first = last + 1
  until not characters[first]
  return rows
end

-- One removed line as rows of colored text, filled up with spaces so that the whole row is red. It is
-- one row, or as many as needed with wrap_width.
local function removed_line_rows(line, part, tab_width, wrap_width)
  local column = 0
  local function show(text)
    text = text:gsub("[^\t]*\t?", function(piece)
      if piece:sub(-1) ~= "\t" then
        column = column + vim.fn.strdisplaywidth(piece)
        return piece
      end
      piece = piece:sub(1, -2)
      column = column + vim.fn.strdisplaywidth(piece)
      local spaces = tab_width - column % tab_width
      column = column + spaces
      return piece .. (" "):rep(spaces)
    end)
    return text
  end

  local pieces = {}
  local function add(text, highlight)
    if text ~= "" then table.insert(pieces, { show(text), highlight }) end
  end
  if part then
    add(line:sub(1, part[1]), "ClaudeRemovedLine")
    add(line:sub(part[1] + 1, part[2]), "ClaudeRemovedText")
    add(line:sub(part[2] + 1), "ClaudeRemovedLine")
  else
    add(line, "ClaudeRemovedLine")
  end
  if wrap_width then return wrap_pieces(pieces, wrap_width) end
  table.insert(pieces, { (" "):rep(math.max(vim.o.columns - column, 1)), "ClaudeRemovedLine" })
  return { pieces }
end

-- Rows above the first line are only visible when the window is told to show them: the removed lines,
-- or side by side, the empty rows next to the lines of the other side
function M.show_lines_above_top(view)
  local windows = M.is_open(view) and { view.inline_window } or { view.before_window, view.after_window }
  for _, window in ipairs(windows) do
    vim.api.nvim_win_call(window, function()
      local rows = window == view.inline_window and view.removed_above_top or vim.fn.diff_filler(1)
      if vim.fn.line "w0" == 1 and rows > 0 then vim.fn.winrestview { topline = 1, topfill = rows } end
    end)
  end
end

-- The ranges of lines that are far from every change, as { first, last }
local function unchanged_ranges(changes, line_count)
  local ranges, next_line = {}, 1
  for _, change in ipairs(changes) do
    local first = math.max(change.after.first, 1)
    local last = math.max(change.after.first + change.after.count - 1, first)
    if first - CONTEXT_LINES - next_line >= 2 then table.insert(ranges, { next_line, first - CONTEXT_LINES - 1 }) end
    next_line = math.max(next_line, last + CONTEXT_LINES + 1)
  end
  if line_count - next_line >= 1 then table.insert(ranges, { next_line, line_count }) end
  return ranges
end

-- nvim-ufo adds its own folds to the windows of a file, such as one for a whole section of Markdown,
-- which would hide the diff. So it leaves the file alone while the line by line window is open.
local function set_ufo(bufnr, is_on)
  local is_installed, ufo = pcall(require, "ufo")
  if is_installed and vim.api.nvim_buf_is_valid(bufnr) then (is_on and ufo.attach or ufo.detach)(bufnr) end
end

-- Rendered Markdown hides a part of the text, and so of the changes. render-markdown leaves windows in diff mode alone,
-- but this window is not in diff mode.
local function set_rendered_markdown(bufnr, is_on)
  local markdown = package.loaded["render-markdown"]
  if not markdown or not vim.api.nvim_buf_is_valid(bufnr) then return end
  local is_wanted = is_on and markdown.get() -- not when <Leader>um has turned it off everywhere
  vim.api.nvim_buf_call(bufnr, function() markdown.set_buf(is_wanted) end)
end

function M.is_markdown(view) return vim.bo[view.after_buffer].filetype == "markdown" end

local plain_rows = {} -- by buffer: the rows that stay plain text while the rest is rendered

-- render-markdown hides a table row that is too wide, and draws its own picture of it. That would also hide the colors of a
-- change, and the removed lines above it. So a changed row keeps its text. Called for everything that the plugin wants to
-- draw (lua/plugins/markdown.lua).
function M.without_changed_rows(bufnr, drawn)
  local rows = plain_rows[bufnr]
  if not rows then return drawn end
  return vim.tbl_filter(function(mark) return not (mark.replace and rows[mark.start_row]) end, drawn)
end

local function find_plain_rows(view, changes)
  local before, after = {}, {}
  for _, change in ipairs(changes) do
    for number = change.before.first, change.before.first + change.before.count - 1 do
      before[number - 1] = true
    end
    for number = change.after.first, change.after.first + change.after.count - 1 do
      after[number - 1] = true
    end
    -- The removed lines are drawn at this one
    if change.after.count == 0 then after[math.max(change.after.first - 1, 0)] = true end
  end
  plain_rows[view.before_buffer], plain_rows[view.after_buffer] = before, after
end

-- The plugin draws nothing in the windows of a diff. Its option for that would change every diff, so it is set for one
-- buffer.
local function allow_rendering_in_diff(bufnr, is_allowed)
  local has_state, state = pcall(function() return require("render-markdown.state").get(bufnr) end)
  if has_state and state.render then state.render.diff = is_allowed end
end

-- Both sides, and the line by line window, which shows the buffer of the AFTER side
function M.apply_rendering(view, changes)
  if not M.is_markdown(view) then return end
  find_plain_rows(view, changes)
  local markdown = package.loaded["render-markdown"]
  local is_on = markdown ~= nil and M.rendered[view.kind or "review"]
  for _, bufnr in ipairs { view.before_buffer, view.after_buffer } do
    if markdown and vim.api.nvim_buf_is_valid(bufnr) then
      allow_rendering_in_diff(bufnr, is_on)
      local window = bufnr == view.before_buffer and view.before_window
        or M.is_open(view) and view.inline_window
        or view.after_window
      -- In the window that you see, because the tables get its width
      vim.api.nvim_win_call(window, function() markdown.set_buf(is_on) end)
    end
  end
  if is_on then return end
  for _, window in pairs { view.before_window, view.after_window, view.inline_window } do
    if vim.api.nvim_win_is_valid(window) then
      vim.api.nvim_set_option_value("conceallevel", 0, { win = window, scope = "local" })
    end
  end
end

-- After the diff, the file is shown as everywhere else
function M.stop_rendering(view)
  for _, bufnr in ipairs { view.before_buffer, view.after_buffer } do
    plain_rows[bufnr] = nil
    if vim.api.nvim_buf_is_valid(bufnr) and vim.bo[bufnr].filetype == "markdown" then
      allow_rendering_in_diff(bufnr, false)
      set_rendered_markdown(bufnr, true)
    end
  end
end

-- Line by line, the folds are made here. Side by side, Neovim makes them for its diff.
function M.apply_folds(view, changes)
  if M.is_open(view) then
    local ranges = M.fold and unchanged_ranges(changes, vim.api.nvim_buf_line_count(view.after_buffer)) or {}
    vim.api.nvim_win_call(view.inline_window, function()
      vim.wo[0][0].foldmethod = "manual"
      vim.cmd "normal! zE"
      vim.wo[0][0].foldenable = M.fold
      vim.wo[0][0].foldlevel = 0
      for _, range in ipairs(ranges) do
        vim.cmd(("%d,%dfold"):format(range[1], range[2]))
      end
    end)
    return
  end
  for _, window in ipairs { view.before_window, view.after_window } do
    vim.api.nvim_win_call(window, function()
      vim.wo[0][0].foldenable = true
      vim.wo[0][0].foldlevel = M.fold and 0 or 99
    end)
  end
end

-- Draws the changes again. changes: as in claude_diff_view.lua
function M.draw(view, changes)
  if not M.is_open(view) then return end
  local bufnr = view.after_buffer
  vim.api.nvim_buf_clear_namespace(bufnr, marks, 0, -1)
  local before_lines = vim.api.nvim_buf_get_lines(view.before_buffer, 0, -1, false)
  local after_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local before_parts, after_parts = differing_parts(before_lines, after_lines)
  if M.is_markdown(view) then find_plain_rows(view, changes) end
  view.removed_above_top = 0
  local window = vim.fn.getwininfo(view.inline_window)[1]
  local wrap_width = M.wrap and math.max(window.width - window.textoff, 10) or nil

  for _, change in ipairs(changes) do
    local before, after = change.before, change.after
    local removed = {}
    for number = before.first, before.first + before.count - 1 do
      vim.list_extend(
        removed,
        removed_line_rows(before_lines[number], before_parts[number], vim.bo[bufnr].tabstop, wrap_width)
      )
    end
    if #removed > 0 then
      -- Above the new lines, or without any, below the line before the gap
      local is_above = after.count > 0 or after.first == 0
      vim.api.nvim_buf_set_extmark(bufnr, marks, math.max(after.first - 1, 0), 0, {
        virt_lines = removed,
        virt_lines_above = is_above,
        virt_lines_overflow = "scroll",
      })
      if is_above and after.first <= 1 then view.removed_above_top = #removed end
    end
    for number = after.first, after.first + after.count - 1 do
      -- Not with line_hl_group: that would cover the color of the changed words
      vim.api.nvim_buf_set_extmark(bufnr, marks, number - 1, 0, {
        end_row = number,
        hl_group = "ClaudeAddedLine",
        hl_eol = true,
        strict = false, -- the last line has no line after it
        priority = 90, -- below the syntax colors
      })
      local part = after_parts[number]
      if part and part[2] > part[1] then
        vim.api.nvim_buf_set_extmark(bufnr, marks, number - 1, part[1], {
          end_col = part[2],
          hl_group = "ClaudeAddedText",
          priority = 250, -- above the syntax colors
        })
      end
    end
  end
  M.apply_folds(view, changes)
  M.show_lines_above_top(view)
end

-- Exactly over the two sides, so that the file tree and the status line stay visible
local function position_over_sides(view)
  local before_position = vim.api.nvim_win_get_position(view.before_window)
  local after_position = vim.api.nvim_win_get_position(view.after_window)
  local function last(position, window, index, size_of) return position[index] + size_of(window) end
  local height, width = vim.api.nvim_win_get_height, vim.api.nvim_win_get_width
  local row, column = math.min(before_position[1], after_position[1]), math.min(before_position[2], after_position[2])
  return {
    relative = "editor",
    row = row,
    col = column,
    height = math.max(
      last(before_position, view.before_window, 1, height),
      last(after_position, view.after_window, 1, height)
    ) - row,
    width = math.max(
      last(before_position, view.before_window, 2, width),
      last(after_position, view.after_window, 2, width)
    ) - column,
  }
end

local function forget_window(view)
  if view.inline_group then vim.api.nvim_del_augroup_by_id(view.inline_group) end
  view.inline_group, view.inline_window = nil, nil
  set_ufo(view.after_buffer, true)
  set_rendered_markdown(view.after_buffer, true)
  if vim.api.nvim_buf_is_valid(view.after_buffer) then
    vim.api.nvim_buf_clear_namespace(view.after_buffer, marks, 0, -1)
  end
end

function M.close(view)
  local window = view.inline_window
  if not window then return end
  if M.is_open(view) then
    local had_focus = vim.api.nvim_get_current_win() == window
    local cursor = vim.api.nvim_win_get_cursor(window)
    forget_window(view)
    if vim.api.nvim_win_is_valid(view.after_window) then
      vim.api.nvim_win_set_cursor(view.after_window, cursor)
      if had_focus then vim.api.nvim_set_current_win(view.after_window) end
    end
    vim.api.nvim_win_close(window, true)
  else
    forget_window(view)
  end
end

-- changes_of(view) finds the changes to draw
function M.open(view, changes_of)
  if M.is_open(view) then return end
  local current_window = vim.api.nvim_get_current_win()
  local take_focus = current_window == view.before_window or current_window == view.after_window
  local cursor = vim.api.nvim_win_get_cursor(view.after_window)
  local config = position_over_sides(view)
  config.border = "none"
  config.zindex = 20 -- below Claude, pickers and messages
  local window = vim.api.nvim_open_win(view.after_buffer, take_focus, config)
  view.inline_window = window
  set_ufo(view.after_buffer, false)
  M.apply_rendering(view, changes_of(view))

  local options = {
    diff = false,
    scrollbind = false,
    cursorbind = false,
    foldmethod = "manual",
    foldlevel = 99,
    foldcolumn = "0",
    number = true,
    relativenumber = false,
    signcolumn = "no",
  }
  for name, value in pairs(options) do
    vim.api.nvim_set_option_value(name, value, { win = window, scope = "local" })
  end
  M.apply_wrap(view)
  if view.show_inline_title then view.show_inline_title(window) end

  local group = vim.api.nvim_create_augroup("user_claude_inline_" .. window, { clear = true })
  view.inline_group = group
  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    group = group,
    buffer = view.after_buffer,
    callback = function() M.draw(view, changes_of(view)) end,
  })
  vim.api.nvim_create_autocmd({ "WinResized", "VimResized" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      local sides_are_open = vim.api.nvim_win_is_valid(view.before_window)
        and vim.api.nvim_win_is_valid(view.after_window)
      if M.is_open(view) and sides_are_open then
        vim.api.nvim_win_set_config(view.inline_window, position_over_sides(view))
        -- The plugin has just fitted the tables to the hidden half below this window
        if M.rendered[view.kind or "review"] then M.apply_rendering(view, changes_of(view)) end
        if M.wrap then M.draw(view, changes_of(view)) end
      end
    end),
  })
  -- The sides are hidden, so moving to one of them means moving to this window
  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    callback = vim.schedule_wrap(function()
      local entered = vim.api.nvim_get_current_win()
      if M.is_open(view) and (entered == view.before_window or entered == view.after_window) then
        vim.api.nvim_set_current_win(view.inline_window)
      end
    end),
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(event)
      local closed = tonumber(event.match)
      if closed == window then
        forget_window(view)
      elseif closed == view.before_window or closed == view.after_window then
        vim.schedule(function() M.close(view) end)
      end
    end,
  })

  M.draw(view, changes_of(view))
  vim.api.nvim_win_set_cursor(window, cursor)
  vim.api.nvim_win_call(window, function() vim.cmd "normal! zz" end)
  M.show_lines_above_top(view)
end

return M
