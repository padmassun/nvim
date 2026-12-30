-- Asks the language server about the name under the cursor: where it is used, or defined. Shows the places in a box
-- below its line, as in VS Code: the code on the left, the list of places on the right. The lines below move down to
-- make room for it. A single definition is opened directly.

local panels = require "user.panels"

local M = {}

-- name: in the title of the box and in messages. goes_there: with a single place, without the box.
local kinds = {
  references = { method = "textDocument/references" },
  definition = { method = "textDocument/definition", name = "definition", goes_there = true },
  type_definition = { method = "textDocument/typeDefinition", name = "type definition", goes_there = true },
  implementation = { method = "textDocument/implementation", name = "implementation", goes_there = true },
  declaration = { method = "textDocument/declaration", name = "declaration", goes_there = true },
}

local MAX_HEIGHT, MIN_HEIGHT = 18, 5 -- of the box with its borders
local MIN_WIDTH_FOR_CODE = 80
local MAX_COLORED_LINES = 20000

local room = vim.api.nvim_create_namespace "user_code_places_room"
local names = vim.api.nvim_create_namespace "user_code_places_names"

-- While it is open:
--   window, buffer   where it was opened, with its view before and scrolloff
--   mark             the empty lines that make room
--   title            of the list
--   files            { path, lines, places } where each place is { file, line, first, last, location, encoding },
--                    counted from 0
--   rows             for each line of the list, { file and maybe place }
--   selected         the place with the cursor
--   shown_file       the file on the left
--   list, code       its panels, each { window, buffer }; no code in a narrow window
local ui

local function notify(message, level) vim.notify(message, level or vim.log.levels.INFO, { title = "Language server" }) end

---------------------------------------------------------------- contents

-- The answer of a server is one location, a list of them, or a list of links. Returns a list of locations.
local function locations_of(result)
  if not result then return {} end
  return vim.tbl_map(function(item)
    if not item.targetUri then return item end
    return { uri = item.targetUri, range = item.targetSelectionRange }
  end, vim.islist(result) and result or { result })
end

-- results: the answers of the servers, by client. The file that was asked about comes first.
local function find_files(results, asked_path)
  local files, by_path, seen = {}, {}, {}
  for client_id, answer in pairs(results) do
    local client = vim.lsp.get_client_by_id(client_id)
    local encoding = client and client.offset_encoding or "utf-16"
    for _, location in ipairs(locations_of(answer.result)) do
      local path = vim.fs.normalize(vim.uri_to_fname(location.uri))
      local file = by_path[path]
      if not file then
        file = { path = path, lines = panels.read(path), places = {} }
        by_path[path] = file
        table.insert(files, file)
      end
      local from, to = location.range.start, location.range["end"]
      local text = file.lines[from.line + 1] or ""
      local first = vim.str_byteindex(text, encoding, from.character, false)
      local last = to.line == from.line and vim.str_byteindex(text, encoding, to.character, false) or #text
      local key = ("%s:%d:%d"):format(path, from.line, first)
      if not seen[key] then
        seen[key] = true
        table.insert(file.places, {
          file = file,
          line = from.line,
          first = first,
          last = last,
          location = location,
          encoding = encoding,
        })
      end
    end
  end
  for _, file in ipairs(files) do
    table.sort(file.places, function(a, b)
      if a.line ~= b.line then return a.line < b.line end
      return a.first < b.first
    end)
  end
  table.sort(files, function(a, b)
    if (a.path == asked_path) ~= (b.path == asked_path) then return a.path == asked_path end
    return a.path < b.path
  end)
  return files
end

local function all_places(files)
  return vim.iter(files or ui.files):map(function(file) return file.places end):flatten():totable()
end

-- The line of a place without its indentation. Starts later when the name would not be visible in this width.
local function text_of(place, width)
  local line = place.file.lines[place.line + 1] or ""
  local start = math.min(#line:match "^%s*", place.first)
  local before = ""
  if vim.api.nvim_strwidth(line:sub(start + 1, place.last)) > width then
    start = math.max(start, place.first - math.floor(width / 3))
    start = start + vim.str_utf_start(line, start + 1)
    before = "…"
  end
  local text = before .. line:sub(start + 1, place.last + width * 4):gsub("\t", " ")
  return text, #before + place.first - start, #before + place.last - start
end

local function draw_list(width)
  local lines, highlights = {}, {}
  ui.rows = {}
  local function highlight(first, last, group) table.insert(highlights, { #lines - 1, first, last, group }) end
  for _, file in ipairs(ui.files) do
    local count = "  " .. #file.places
    local path = panels.shorten(vim.fn.fnamemodify(file.path, ":~:."), width - 1 - #count)
    table.insert(lines, " " .. path .. count)
    table.insert(ui.rows, { file = file })
    highlight(0, #path + 1, "Directory")
    highlight(#path + 1, #path + 1 + #count, "PanelHint")
    for _, place in ipairs(file.places) do
      local number = ("%5d  "):format(place.line + 1)
      local text, first, last = text_of(place, width - #number)
      table.insert(lines, number .. text)
      table.insert(ui.rows, { file = file, place = place })
      highlight(0, #number, "PanelNumber")
      highlight(#number + first, #number + last, "PanelCurrent")
    end
  end
  panels.set_lines(ui.list.buffer, lines, highlights)
end

local function draw_code(width)
  if not ui.code then return end
  local place, buffer, window = ui.selected, ui.code.buffer, ui.code.window
  local file = place.file
  if ui.shown_file ~= file then
    ui.shown_file = file
    panels.color_code(buffer, nil)
    panels.set_lines(buffer, file.lines, {})
    local open_buffer = panels.loaded_buffer(file.path)
    vim.bo[buffer].tabstop = open_buffer and vim.bo[open_buffer].tabstop or vim.o.tabstop
    if #file.lines <= MAX_COLORED_LINES then
      local filetype = open_buffer and vim.bo[open_buffer].filetype
        or vim.filetype.match { filename = file.path, contents = file.lines }
      panels.color_code(buffer, filetype)
    end
  end
  local path = panels.shorten(vim.fn.fnamemodify(file.path, ":~:."), width - 2)
  vim.api.nvim_win_set_config(window, { title = " " .. path .. " " })
  vim.wo[window].number = true
  vim.wo[window].cursorline = true

  vim.api.nvim_buf_clear_namespace(buffer, names, 0, -1)
  local last_line = vim.api.nvim_buf_line_count(buffer) - 1
  for _, other in ipairs(file.places) do
    if other.line <= last_line then
      vim.api.nvim_buf_set_extmark(buffer, names, other.line, other.first, {
        end_col = other.last,
        hl_group = other == place and "CurSearch" or "LspReferenceText",
        priority = 250, -- above the syntax colors
      })
    end
  end
  vim.api.nvim_win_call(window, function()
    vim.fn.winrestview { leftcol = 0 }
    vim.api.nvim_win_set_cursor(window, { math.min(place.line, last_line) + 1, place.first })
    vim.cmd "normal! zz"
  end)
end

---------------------------------------------------------------- windows

local function anchor_line() return vim.api.nvim_buf_get_extmark_by_id(ui.buffer, room, ui.mark, {})[1] end

local function make_room(line, height)
  local empty_lines = {}
  for _ = 1, height do
    table.insert(empty_lines, { { "" } })
  end
  ui.mark = vim.api.nvim_buf_set_extmark(ui.buffer, room, line, 0, { id = ui.mark, virt_lines = empty_lines })
end

-- The rows on the screen, counted from 0, below the line and below the window. Nothing when the line is not visible.
local function find_space(line)
  -- Without line breaks, the start of a long line can be outside the window. The cursor is always inside.
  local cursor = vim.api.nvim_win_get_cursor(ui.window)
  local column = not vim.wo[ui.window].wrap and cursor[1] == line + 1 and cursor[2] + 1 or 1
  local position = vim.fn.screenpos(ui.window, line + 1, column)
  if position.row == 0 then return nil end
  local size = vim.api.nvim_win_text_height(ui.window, { start_row = line, end_row = line })
  local height = size.all - size.fill -- more than 1 for a long line, without the empty lines
  local info = vim.fn.getwininfo(ui.window)[1]
  local winbar = info.winbar or 0
  return position.row - 1 + height, info.winrow - 1 + winbar + info.height
end

-- Scrolls the code up until the box fits below its line
local function scroll_to_fit(line, height)
  vim.api.nvim_win_call(ui.window, function()
    for _ = 1, vim.api.nvim_win_get_height(0) do
      local top, bottom = find_space(line)
      if not top or top + height <= bottom then return end
      vim.cmd.normal { vim.keycode "<C-e>", bang = true }
    end
  end)
end

-- Opens the panels, or moves them. Returns false when there is no room.
local function place_panels(may_scroll)
  if vim.api.nvim_win_get_buf(ui.window) ~= ui.buffer then return false end
  local line = anchor_line()
  if not line then return false end
  local window_height = vim.api.nvim_win_get_height(ui.window)
  if may_scroll then
    local wanted = math.min(MAX_HEIGHT, #all_places() + #ui.files + 2)
    local height =
      math.max(math.min(wanted, math.floor(window_height / 2)), math.min(10, window_height - 3), MIN_HEIGHT)
    make_room(line, height)
    scroll_to_fit(line, height)
    ui.height = height
  end
  local top, bottom = find_space(line)
  if not top then return false end
  local height = math.min(ui.height, bottom - top)
  if height < MIN_HEIGHT then return false end

  local left = vim.api.nvim_win_get_position(ui.window)[2]
  local width = vim.api.nvim_win_get_width(ui.window)
  local has_code = width >= MIN_WIDTH_FOR_CODE
  local list_width = has_code and math.max(34, math.floor(width * 0.38)) or width
  if has_code then
    local place = { row = top, col = left, width = width - list_width - 2, height = height - 2 }
    panels.show(ui, "code", place, {})
  elseif ui.code then
    vim.api.nvim_win_close(ui.code.window, true)
    ui.code, ui.shown_file = nil, nil
  end
  panels.show(
    ui,
    "list",
    { row = top, col = left + width - list_width, width = list_width - 2, height = height - 2 },
    { title = " " .. ui.title .. " ", footer = " ? keys " }
  )
  ui.code_width, ui.list_width = width - list_width - 2, list_width - 2
  return true
end

local function mark_active_panel(active)
  for _, name in ipairs { "list", "code" } do
    if ui[name] then vim.wo[ui[name].window].winhighlight = name == active and "FloatBorder:PanelActive" or "" end
  end
end

local function show_selection()
  for index, row in ipairs(ui.rows) do
    if row.place == ui.selected then vim.api.nvim_win_set_cursor(ui.list.window, { index, 0 }) end
  end
  draw_code(ui.code_width)
end

---------------------------------------------------------------- actions

local function close()
  local closed = ui
  ui = nil
  if not closed then return end
  pcall(vim.api.nvim_del_augroup_by_name, "user_code_places")
  local focused = vim.api.nvim_get_current_win()
  local was_inside = false
  for _, name in ipairs { "help", "list", "code" } do
    if closed[name] and closed[name].window == focused then was_inside = true end
  end
  if vim.api.nvim_buf_is_valid(closed.buffer) then vim.api.nvim_buf_clear_namespace(closed.buffer, room, 0, -1) end
  if vim.api.nvim_win_is_valid(closed.window) then
    if was_inside then vim.api.nvim_set_current_win(closed.window) end
    vim.api.nvim_set_option_value("scrolloff", closed.scrolloff, { win = closed.window, scope = "local" })
    vim.api.nvim_win_call(closed.window, function()
      local view = vim.fn.winsaveview()
      local is_same_file = vim.api.nvim_win_get_buf(0) == closed.buffer
      -- Not after a click somewhere else in the code
      if is_same_file and view.lnum == closed.view.lnum and view.col == closed.view.col then
        vim.fn.winrestview(closed.view)
      end
    end)
  end
  for _, name in ipairs { "help", "list", "code" } do
    local part = closed[name]
    if part and vim.api.nvim_win_is_valid(part.window) then vim.api.nvim_win_close(part.window, true) end
  end
end

local function go_to(place)
  vim.lsp.util.show_document(place.location, place.encoding, { focus = true, reuse_win = false })
end

-- From the list to its place, from the code to the line with the cursor
local function go_to_file()
  local place = ui.selected
  local position = nil
  if ui.code and vim.api.nvim_get_current_win() == ui.code.window then
    position = vim.api.nvim_win_get_cursor(ui.code.window)
  end
  close()
  go_to(place)
  if position then
    pcall(vim.api.nvim_win_set_cursor, 0, position)
    vim.cmd "normal! zv"
  end
end

local function move_selection(step)
  return function()
    local places = all_places()
    for index, place in ipairs(places) do
      if place == ui.selected then
        ui.selected = places[math.max(1, math.min(#places, index + step * vim.v.count1))]
        return show_selection()
      end
    end
  end
end

local function next_panel()
  if not ui.code then return end
  local name = vim.api.nvim_get_current_win() == ui.list.window and "code" or "list"
  vim.api.nvim_set_current_win(ui[name].window)
end

---------------------------------------------------------------- keys

local show_keys

-- See panels.set_keys. The help window (?) shows these too.
local list_keys = {
  { { "j", "<Down>" }, "Next place", move_selection(1), "j" },
  { { "k", "<Up>" }, "Previous place", move_selection(-1), "k" },
}

local general_keys = {
  { { "<CR>", "<2-LeftMouse>" }, "Go there. Ctrl+O goes back", go_to_file, "Enter" },
  { { "<Tab>" }, "The list, or the code to scroll in it", next_panel, "Tab" },
  { { "q", "<Esc>" }, "Close", close, "q  Esc" },
  { { "?" }, "Show or hide these keys", function() show_keys() end },
}

show_keys = function()
  local focused = vim.api.nvim_get_current_win()
  panels.show_keys(
    ui,
    { { "List", list_keys }, { "List and code", general_keys } },
    function() vim.api.nvim_set_current_win(focused) end
  )
end

---------------------------------------------------------------- open

local function add_keys()
  panels.set_keys(ui.list.buffer, "n", list_keys)
  panels.set_keys(ui.list.buffer, "n", general_keys)
  if ui.code then panels.set_keys(ui.code.buffer, "n", general_keys) end
end

local function redraw(may_scroll)
  local had_code = ui.code ~= nil
  local focused = vim.api.nvim_get_current_win()
  if not place_panels(may_scroll) then return close() end
  if not vim.api.nvim_win_is_valid(focused) then vim.api.nvim_set_current_win(ui.list.window) end
  if ui.code and not had_code then add_keys() end
  draw_list(ui.list_width)
  show_selection()
end

local function watch()
  local group = vim.api.nvim_create_augroup("user_code_places", { clear = true })
  -- The cursor also moves with a mouse click, G and so on. A file name stands for its first place.
  vim.api.nvim_create_autocmd("CursorMoved", {
    group = group,
    buffer = ui.list.buffer,
    callback = function()
      local row = ui.rows[vim.api.nvim_win_get_cursor(ui.list.window)[1]]
      local place = row.place or row.file.places[1]
      if place ~= ui.selected or not row.place then
        ui.selected = place
        show_selection()
      end
    end,
  })
  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = vim.schedule_wrap(function()
      if ui then redraw(true) end
    end),
  })
  vim.api.nvim_create_autocmd({ "WinScrolled", "WinResized" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      if ui and vim.api.nvim_win_is_valid(ui.window) and not place_panels(false) then close() end
    end),
  })
  -- Closes when you go to another window, or close one of these with :q
  vim.api.nvim_create_autocmd({ "WinEnter", "WinClosed" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      if not ui then return end
      local focused = vim.api.nvim_get_current_win()
      local is_inside = false
      for _, name in ipairs { "list", "code", "help" } do
        if ui[name] and not vim.api.nvim_win_is_valid(ui[name].window) then return close() end
        if ui[name] and ui[name].window == focused then
          is_inside = true
          if name ~= "help" then mark_active_panel(name) end
        end
      end
      if not is_inside or not vim.api.nvim_win_is_valid(ui.window) then close() end
    end),
  })
end

-- The place with the cursor, when it is on one of them
local function find_current(files, path, cursor)
  return vim.iter(all_places(files)):find(function(place)
    if place.file.path ~= path or place.line ~= cursor[1] - 1 then return false end
    return place.first <= cursor[2] and cursor[2] <= place.last
  end)
end

local function open(files, title, current)
  local window = vim.api.nvim_get_current_win()
  vim.cmd "normal! zv" -- no closed fold on this line
  ui = {
    window = window,
    buffer = vim.api.nvim_get_current_buf(),
    view = vim.fn.winsaveview(),
    scrolloff = vim.api.nvim_get_option_value("scrolloff", { win = window, scope = "local" }),
    title = title,
    files = files,
    selected = current or files[1].places[1],
  }

  -- Only in this window, also when another one shows the same file. Without this function, both get the empty lines.
  if vim.api.nvim__ns_set then pcall(vim.api.nvim__ns_set, room, { wins = { window } }) end
  vim.api.nvim_set_option_value("scrolloff", 0, { win = window, scope = "local" })
  panels.set_colors()
  make_room(ui.view.lnum - 1, MIN_HEIGHT)
  if not place_panels(true) then
    close()
    return notify("This window is too small to show the places", vim.log.levels.WARN)
  end
  draw_list(ui.list_width)
  vim.wo[ui.list.window].cursorline = true
  add_keys()
  vim.api.nvim_set_current_win(ui.list.window)
  mark_active_panel "list"
  show_selection()
  watch()
end

-- The file of the selected place, while the box is open
function M.path() return ui and ui.selected.file.path end

-- kind: one of the names in "kinds"
function M.show(kind)
  close()
  local method, name, goes_there = kinds[kind].method, kinds[kind].name, kinds[kind].goes_there
  local window, buffer = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  local cursor, change = vim.api.nvim_win_get_cursor(window), vim.api.nvim_buf_get_changedtick(buffer)
  local word = vim.fn.expand "<cword>"
  if word == "" then return notify "There is no name here" end
  local function params(client)
    local position = vim.lsp.util.make_position_params(window, client.offset_encoding)
    if kind == "references" then position.context = { includeDeclaration = true } end
    return position
  end
  local has_answer = false
  vim.defer_fn(function()
    if not has_answer then notify "Searching…" end
  end, 1000)
  vim.lsp.buf_request_all(buffer, method, params, function(results)
    has_answer = true
    -- Not when you went on in the meantime
    if vim.api.nvim_get_current_win() ~= window or vim.api.nvim_get_current_buf() ~= buffer then return end
    if not vim.deep_equal(vim.api.nvim_win_get_cursor(window), cursor) then return end
    if vim.api.nvim_buf_get_changedtick(buffer) ~= change or vim.fn.mode() ~= "n" then return end
    local path = vim.fs.normalize(vim.api.nvim_buf_get_name(buffer))
    local files = find_files(results, path)
    local places, current = all_places(files), find_current(files, path, cursor)
    if #places == 1 and goes_there then
      if current then return notify(("This is the only %s of %s"):format(name, word)) end
      return go_to(places[1])
    elseif #places > 0 then
      local text = goes_there and name:gsub("^%l", string.upper) .. "s of " .. word or word
      return open(files, ("%s: %d %s"):format(text, #places, #places == 1 and "place" or "places"), current)
    end
    for _, answer in pairs(results) do
      if answer.err then return notify(answer.err.message, vim.log.levels.WARN) end
    end
    notify(("Found no %s of %s"):format(name or "use", word))
  end)
end

return M
