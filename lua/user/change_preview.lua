-- Shows changes in one or more files before they are made (in answer_list.lua): the choices and the list of places on the
-- left, a diff on the right. Each place can be accepted or rejected. It changes nothing itself.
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

-- Of the open list: the options of open(), and
--   accepted   true for each accepted place
--   diff_line  for each place and file, its line in the diff
local ui

---------------------------------------------------------------- contents

local function count_accepted(places)
  return #vim.tbl_filter(function(place) return ui.accepted[place] end, places)
end

local function all_places()
  return vim.iter(ui.files):map(function(file) return file.places end):flatten():totable()
end

local check_marks = { all = { "✓", "Added" }, some = { "●", "DiagnosticWarn" }, none = { "✗", "Removed" } }

-- The choices, then each file with its places
local function find_items()
  local total, accepted = #all_places(), count_accepted(all_places())
  local items = { { choice = "all", text = ("Accept all (%d)"):format(total) } }
  if accepted < total then
    table.insert(items, { choice = "checked", text = ("Accept checked (%d)"):format(accepted) })
  end
  table.insert(items, { choice = "cancel", text = "Cancel" })
  for _, file in ipairs(ui.files) do
    local name = vim.fn.fnamemodify(file.path, ":~:.")
    table.insert(items, { file = file, places = file.places, text = name })
    for _, place in ipairs(file.places) do
      local text = place.description or vim.trim(file.lines[place.first[1] + 1] or "")
      table.insert(items, { file = file, place = place, places = { place }, text = text })
    end
  end
  for _, item in ipairs(items) do
    item.name = "Changes"
    item.path = item.file and item.file.path
  end
  return items
end

local function format(item)
  if item.choice then return { { item.text } } end
  local accepted = count_accepted(item.places)
  local mark, color = unpack(check_marks[accepted == #item.places and "all" or accepted == 0 and "none" or "some"])
  local text_color = accepted == 0 and "PanelHint" or nil
  if not item.place then
    return {
      { mark .. " ", color },
      { item.text, text_color or "Directory" },
      { ("  %d/%d"):format(accepted, #item.places), "PanelHint" },
    }
  end
  return {
    { "  " .. mark .. " ", color },
    { item.place.first and ("%3d  "):format(item.place.first[1] + 1) or "", "PanelNumber" },
    { item.text, text_color },
  }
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

local function draw_diff(item, buffer, window)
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
  panels.set_lines(buffer, lines, highlights)

  vim.wo[window].wrap = false
  vim.wo[window].cursorline = item.place ~= nil
  vim.api.nvim_win_set_cursor(window, { ui.diff_line[item.place or item.file] or 1, 0 })
  vim.api.nvim_win_call(window, function() vim.cmd(item.place and "normal! zz" or "normal! zt") end)
end

---------------------------------------------------------------- open

local function finish(item, close)
  local apply, accepted = ui.apply, ui.accepted
  if item.choice == "all" then
    for _, place in ipairs(all_places()) do
      accepted[place] = true
    end
  end
  close()
  if item.choice ~= "cancel" and next(accepted) then vim.schedule(function() apply(accepted) end) end
end

function M.open(options)
  panels.set_colors()
  ui = vim.tbl_extend("error", options, { accepted = {} })

  local selected -- the line of the list to go to: "Accept checked" comes and goes, so its number changes
  local function answer(places, accept, item)
    if not places then return end
    if accept == nil then accept = count_accepted(places) < #places end
    for _, place in ipairs(places) do
      ui.accepted[place] = accept or nil
    end
    selected = item
  end
  local function answer_item(accept)
    return function(item) answer(item and item.places, accept, item) end
  end
  local function answer_all(accept)
    return function(item) answer(all_places(), accept, item) end
  end
  answer(all_places(), true)

  require("user.answer_list").open {
    title = ui.title,
    items = find_items,
    format = format,
    draw = draw_diff,
    open = finish,
    enter = "Make the accepted changes, or cancel",
    keep_order = true,
    search_enter = "list", -- so that the end of a search does not change files
    keys = {
      { "<Space>", "Accept or deny it", answer_item(nil), label = "Space" },
      { "a", "Accept it", answer_item(true) },
      { "d", "Deny it", answer_item(false) },
      { "r", "Reject it, the same as d", answer_item(false) },
      { "A", "Check all places", answer_all(true) },
      { "D", "Uncheck all places", answer_all(false) },
      { "R", "Reject all places, the same as D", answer_all(false) },
    },
    selected = function(item)
      return selected and item.choice == selected.choice and item.file == selected.file and item.place == selected.place
    end,
  }
end

return M
