-- Shows changes in one or more files before they are made, laid out like lazygit: the choices and the list of places on
-- the left, a diff on the right. Each place can be accepted or rejected. It changes nothing itself.
--
-- open {
--   title     such as "Rename a to b"
--   files     { path, lines (the text now), places } in the order to show them, where each place is
--               { first = { line, byte }, last = { line, byte }, text = "the new text" }, counted from 0, or
--               { description = "..." } for something that is not text, such as a new name for the file
--   apply     function(accepted), called with a table that has true for each accepted place
-- }

local panels = require "user.panels"

local M = {}

local CONTEXT_LINES = 3

-- While it is open: the options of open(), and
--   choices, places, diff   its panels
--   rows       from top to bottom: { panel, line, and either choice, or file and maybe place }
--   selected   the number of the row with the cursor
--   accepted   true for each accepted place
--   diff_line  for each place and file, its line in the diff
--   previous_window
local ui

---------------------------------------------------------------- contents

local function count_accepted(places)
  return #vim.tbl_filter(function(place) return ui.accepted[place] end, places)
end

local function all_places()
  return vim.iter(ui.files):map(function(file) return file.places end):flatten():totable()
end

local function find_rows()
  local total, accepted = #all_places(), count_accepted(all_places())
  local rows = { { panel = "choices", choice = "all", text = ("Accept all (%d)"):format(total) } }
  if accepted < total then
    table.insert(rows, { panel = "choices", choice = "checked", text = ("Accept checked (%d)"):format(accepted) })
  end
  table.insert(rows, { panel = "choices", choice = "cancel", text = "Cancel" })
  for _, file in ipairs(ui.files) do
    table.insert(rows, { panel = "places", file = file })
    for _, place in ipairs(file.places) do
      table.insert(rows, { panel = "places", file = file, place = place })
    end
  end
  return rows
end

local check_marks = { all = { "✓", "Added" }, some = { "●", "DiagnosticWarn" }, none = { "✗", "Removed" } }

local function draw_choices()
  local lines, highlights = {}, {}
  for _, row in ipairs(ui.rows) do
    if row.choice then
      table.insert(lines, " " .. row.text)
      row.line = #lines
    end
  end
  panels.set_lines(ui.choices.buffer, lines, highlights)
end

local function draw_places(width)
  local lines, highlights = {}, {}
  for _, row in ipairs(ui.rows) do
    if row.file then
      local places = row.place and { row.place } or row.file.places
      local accepted = count_accepted(places)
      local mark, color = unpack(check_marks[accepted == #places and "all" or accepted == 0 and "none" or "some"])
      local before, text, after = " " .. mark .. " ", nil, ""
      local text_color = accepted == 0 and "PanelHint" or nil
      if not row.place then
        after = ("  %d/%d"):format(accepted, #places)
        text = panels.shorten(vim.fn.fnamemodify(row.file.path, ":~:."), width - 4 - #after)
        text_color = text_color or "Directory"
      else
        before = "  " .. before
        if row.place.description then
          text = row.place.description
        else
          local line = row.place.first[1]
          before = before .. ("%3d  "):format(line + 1)
          text = vim.trim(row.file.lines[line + 1] or "")
        end
      end
      table.insert(lines, before .. text .. after)
      row.line = #lines
      local mark_start = before:find(mark, 1, true) - 1
      table.insert(highlights, { #lines - 1, 0, #before, "PanelNumber" })
      table.insert(highlights, { #lines - 1, mark_start, mark_start + #mark, color })
      if text_color then table.insert(highlights, { #lines - 1, #before, #before + #text, text_color }) end
      if after ~= "" then
        table.insert(highlights, { #lines - 1, #before + #text, #before + #text + #after, "PanelHint" })
      end
    end
  end
  panels.set_lines(ui.places.buffer, lines, highlights)
end

-- The places of a file that touch the same lines, with those lines: { first, last, places }
local function find_blocks(file)
  local blocks = {}
  for _, place in ipairs(file.places) do
    if place.first then
      local block = blocks[#blocks]
      if not block or place.first[1] > block.last then
        block = { first = place.first[1], last = place.last[1], places = {} }
        table.insert(blocks, block)
      end
      block.last = math.max(block.last, place.last[1])
      table.insert(block.places, place)
    end
  end
  return blocks
end

-- The lines of a block after its accepted changes. Also where the changed parts are, before and after:
-- { line in the block, first byte, last byte }
local function change_block(file, block)
  local text = table.concat(vim.list_slice(file.lines, block.first + 1, block.last + 1), "\n")
  local line_starts, start = {}, 0
  for line = block.first, block.last do
    line_starts[line] = start
    start = start + #(file.lines[line + 1] or "") + 1
  end

  local pieces, position, length = {}, 0, 0
  local ranges_before, ranges_after = {}, {} -- in the whole text
  local function add(piece)
    table.insert(pieces, piece)
    length = length + #piece
  end
  for _, place in ipairs(block.places) do
    if ui.accepted[place] then
      local first = line_starts[place.first[1]] + place.first[2]
      local last = line_starts[place.last[1]] + place.last[2]
      add(text:sub(position + 1, first))
      table.insert(ranges_before, { first, last })
      table.insert(ranges_after, { length, length + #place.text })
      add(place.text)
      position = last
    end
  end
  add(text:sub(position + 1))

  local function split(whole, ranges)
    local lines, parts, line_start = vim.split(whole, "\n", { plain = true }), {}, 0
    for index, line in ipairs(lines) do
      for _, range in ipairs(ranges) do
        local first, last = math.max(range[1] - line_start, 0), math.min(range[2] - line_start, #line)
        if first < last then table.insert(parts, { index, first, last }) end
      end
      line_start = line_start + #line + 1
    end
    return lines, parts
  end
  local before_lines, before_parts = split(text, ranges_before)
  local after_lines, after_parts = split(table.concat(pieces), ranges_after)
  return before_lines, before_parts, after_lines, after_parts
end

local function draw_diff()
  local lines, highlights = {}, {}
  ui.diff_line = {}

  local function add(number, sign, text, line_color, text_color)
    local before = number and ("%5d %s "):format(number, sign) or "      " .. sign .. " "
    table.insert(lines, before .. text)
    table.insert(highlights, { #lines - 1, 0, #before, "PanelNumber" })
    if line_color then table.insert(highlights, { #lines - 1, 0, -1, line_color }) end
    if text_color then table.insert(highlights, { #lines - 1, #before, #lines[#lines], text_color }) end
    return #before
  end
  local function add_changed(first, sign, changed_lines, parts, line_color, part_color)
    local start = #lines
    local indent = 0
    for index, line in ipairs(changed_lines) do
      indent = add(first + index, sign, line, line_color)
    end
    for _, part in ipairs(parts) do
      table.insert(highlights, { start + part[1] - 1, indent + part[2], indent + part[3], part_color })
    end
  end

  for _, file in ipairs(ui.files) do
    if #lines > 0 then table.insert(lines, "") end
    table.insert(lines, " " .. vim.fn.fnamemodify(file.path, ":~:."))
    table.insert(highlights, { #lines - 1, 0, #lines[#lines], "Directory" })
    ui.diff_line[file] = #lines

    for _, place in ipairs(file.places) do
      if place.description then
        table.insert(lines, " " .. place.description)
        local color = ui.accepted[place] and "Added" or "PanelHint"
        table.insert(highlights, { #lines - 1, 0, #lines[#lines], color })
        ui.diff_line[place] = #lines
      end
    end

    local next_line = 0 -- the first one that is not shown yet
    local function add_unchanged(first, last)
      for line = math.max(first, next_line), math.min(last, #file.lines - 1) do
        add(line + 1, " ", file.lines[line + 1])
        next_line = line + 1
      end
    end
    local blocks = find_blocks(file)
    for index, block in ipairs(blocks) do
      if index > 1 then add_unchanged(next_line, math.min(next_line + CONTEXT_LINES, block.first) - 1) end
      if index > 1 and block.first - CONTEXT_LINES > next_line then
        table.insert(lines, "    ⋯")
        table.insert(highlights, { #lines - 1, 0, #lines[#lines], "PanelNumber" })
      end
      add_unchanged(block.first - CONTEXT_LINES, block.first - 1)

      for _, place in ipairs(block.places) do
        ui.diff_line[place] = #lines + 1
      end
      if count_accepted(block.places) == 0 then
        for line = block.first, block.last do
          add(line + 1, " ", file.lines[line + 1] or "", nil, "PanelHint")
        end
      else
        local before_lines, before_parts, after_lines, after_parts = change_block(file, block)
        add_changed(block.first, "-", before_lines, before_parts, "ClaudeRemovedLine", "ClaudeRemovedText")
        add_changed(block.first, "+", after_lines, after_parts, "ClaudeAddedLine", "ClaudeAddedText")
      end
      next_line = block.last + 1
    end
    if #blocks > 0 then add_unchanged(next_line, next_line + CONTEXT_LINES - 1) end
  end
  panels.set_lines(ui.diff.buffer, lines, highlights)
end

---------------------------------------------------------------- windows

-- Room for all windows without their borders. In a narrow Neovim, the diff is below the lists.
local function find_layout(choice_count)
  local width = math.max(24, math.min(vim.o.columns - 2, math.floor(vim.o.columns * 0.9)))
  local height = math.max(11, math.min(vim.o.lines - 3, math.floor(vim.o.lines * 0.8)))
  local top = math.max(0, math.floor((vim.o.lines - 1 - height) / 2))
  local left = math.max(0, math.floor((vim.o.columns - width) / 2))
  local places_top = top + choice_count + 2
  if width >= 90 then
    local list_width = math.floor(width * 0.4)
    return {
      choices = { row = top, col = left, width = list_width - 2, height = choice_count },
      places = { row = places_top, col = left, width = list_width - 2, height = height - choice_count - 4 },
      diff = { row = top, col = left + list_width, width = width - list_width - 2, height = height - 2 },
    }
  end
  local for_places_and_diff = math.max(2, height - choice_count - 6)
  local places_height = math.max(1, math.floor(for_places_and_diff / 2))
  return {
    choices = { row = top, col = left, width = width - 2, height = choice_count },
    places = { row = places_top, col = left, width = width - 2, height = places_height },
    diff = {
      row = places_top + places_height + 2,
      col = left,
      width = width - 2,
      height = for_places_and_diff - places_height,
    },
  }
end

local function mark_active_panel(active)
  for _, name in ipairs { "choices", "places", "diff" } do
    vim.wo[ui[name].window].winhighlight = name == active and "FloatBorder:PanelActive" or ""
  end
end

-- The cursor goes to the selected row, and the diff to its place
local function show_selection()
  local row = ui.rows[ui.selected]
  for _, name in ipairs { "choices", "places" } do
    vim.wo[ui[name].window].cursorline = name == row.panel
  end
  mark_active_panel(row.panel)
  vim.api.nvim_win_set_cursor(ui[row.panel].window, { row.line, 0 })
  vim.api.nvim_set_current_win(ui[row.panel].window)

  local line = ui.diff_line[row.place or row.file] or 1
  vim.wo[ui.diff.window].cursorline = row.place ~= nil
  vim.api.nvim_win_set_cursor(ui.diff.window, { line, 0 })
  vim.api.nvim_win_call(ui.diff.window, function() vim.cmd(row.place and "normal! zz" or "normal! zt") end)
end

local function draw()
  local before = ui.rows and ui.rows[ui.selected]
  ui.rows = find_rows()
  local choice_count = #vim.tbl_filter(function(row) return row.choice ~= nil end, ui.rows)
  local layout = find_layout(choice_count)
  panels.show(ui, "choices", layout.choices, { title = " " .. ui.title .. " " })
  panels.show(ui, "places", layout.places, { title = " Places ", footer = " ? keys " })
  panels.show(ui, "diff", layout.diff, { title = " Changes " })
  draw_choices()
  draw_places(layout.places.width)
  draw_diff()

  ui.selected = 1
  for index, row in ipairs(ui.rows) do
    local is_same = before and row.choice == before.choice and row.file == before.file and row.place == before.place
    if is_same then ui.selected = index end
  end
  show_selection()
end

---------------------------------------------------------------- actions

local function close()
  local closed = ui
  ui = nil
  if not closed then return end
  vim.api.nvim_del_augroup_by_name "user_change_preview"
  if vim.api.nvim_win_is_valid(closed.previous_window) then vim.api.nvim_set_current_win(closed.previous_window) end
  for _, name in ipairs { "help", "choices", "places", "diff" } do
    local part = closed[name]
    if part and vim.api.nvim_win_is_valid(part.window) then vim.api.nvim_win_close(part.window, true) end
  end
end

local function finish()
  local choice = ui.rows[ui.selected].choice
  local apply, accepted = ui.apply, ui.accepted
  if choice == "all" then
    for _, place in ipairs(all_places()) do
      accepted[place] = true
    end
  end
  close()
  if choice ~= "cancel" and next(accepted) then apply(accepted) end
end

-- accept: true, false, or nil for the opposite of now
local function answer(places, accept)
  if accept == nil then accept = count_accepted(places) < #places end
  for _, place in ipairs(places) do
    ui.accepted[place] = accept or nil
  end
  draw()
end

local function answer_selected(accept)
  return function()
    local row = ui.rows[ui.selected]
    if row.file then answer(row.place and { row.place } or row.file.places, accept) end
  end
end

local function move_selection(step)
  return function()
    ui.selected = math.max(1, math.min(#ui.rows, ui.selected + step * vim.v.count1))
    show_selection()
  end
end

local function go_to_panel(name)
  for index, row in ipairs(ui.rows) do
    if row.panel == name then
      ui.selected = index
      break
    end
  end
  show_selection()
end

local function next_panel()
  local window = vim.api.nvim_get_current_win()
  if window == ui.choices.window then
    go_to_panel "places"
  elseif window == ui.places.window then
    mark_active_panel "diff"
    vim.api.nvim_set_current_win(ui.diff.window)
  else
    go_to_panel "choices"
  end
end

---------------------------------------------------------------- keys

local show_keys

-- See panels.set_keys. The help window (?) shows these too.
local general_keys = {
  { { "<Tab>" }, "Next panel", next_panel, "Tab" },
  { { "q", "<Esc>" }, "Cancel, nothing changes", close, "q  Esc" },
  { { "?" }, "Show or hide these keys", function() show_keys() end },
}

local list_keys = {
  { { "<CR>" }, "Do it. On a place: accept checked", finish, "Enter" },
  { { "j", "<Down>" }, "Down", move_selection(1), "j" },
  { { "k", "<Up>" }, "Up", move_selection(-1), "k" },
  { { "<Space>" }, "Accept or reject the place or file", answer_selected(nil), "Space" },
  { { "a" }, "Accept it", answer_selected(true) },
  { { "d" }, "Reject it", answer_selected(false) },
  { { "A" }, "Check all places", function() answer(all_places(), true) end },
  { { "D" }, "Uncheck all places", function() answer(all_places(), false) end },
}

show_keys = function()
  local focused = vim.api.nvim_get_current_win()
  panels.show_keys(
    ui,
    { { "Choices and places", list_keys }, { "In all panels", general_keys } },
    function() vim.api.nvim_set_current_win(focused) end
  )
end

---------------------------------------------------------------- open

local function is_own_window(window)
  for _, name in ipairs { "choices", "places", "diff", "help" } do
    if ui[name] and ui[name].window == window then return true end
  end
  return false
end

local function watch()
  local group = vim.api.nvim_create_augroup("user_change_preview", { clear = true })
  -- The cursor also moves with a mouse click, G and so on
  for _, name in ipairs { "choices", "places" } do
    vim.api.nvim_create_autocmd("CursorMoved", {
      group = group,
      buffer = ui[name].buffer,
      callback = function()
        local line = vim.api.nvim_win_get_cursor(ui[name].window)[1]
        for index, row in ipairs(ui.rows) do
          if row.panel == name and row.line == line and index ~= ui.selected then
            ui.selected = index
            return show_selection()
          end
        end
      end,
    })
  end
  vim.api.nvim_create_autocmd("VimResized", { group = group, callback = draw })
  -- Everything closes when you go to another window, or close one of these with :q
  vim.api.nvim_create_autocmd({ "WinEnter", "WinClosed" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      if not ui then return end
      local is_complete = vim
        .iter({ "choices", "places", "diff" })
        :all(function(name) return vim.api.nvim_win_is_valid(ui[name].window) end)
      local window = vim.api.nvim_get_current_win()
      if is_complete and is_own_window(window) then return end
      if not is_own_window(window) then ui.previous_window = window end
      close()
    end),
  })
end

function M.open(options)
  close()
  require "user.claude_inline_view" -- has the colors of the diff
  panels.set_colors()
  ui = vim.tbl_extend("error", options, { accepted = {}, previous_window = vim.api.nvim_get_current_win() })
  for _, place in ipairs(all_places()) do
    ui.accepted[place] = true
  end
  draw()
  for _, name in ipairs { "choices", "places" } do
    panels.set_keys(ui[name].buffer, "n", list_keys)
  end
  for _, name in ipairs { "choices", "places", "diff" } do
    panels.set_keys(ui[name].buffer, "n", general_keys)
  end
  watch()
end

return M
