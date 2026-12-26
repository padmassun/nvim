-- The pinned files, which harpoon keeps, and the other open files: two panels with a search field and a preview, laid
-- out like lazygit. Opened with <Leader>hh or <Leader>fb.

local M = {}

local marks = vim.api.nvim_create_namespace "user_file_list"

local PREVIEW_LINES = 5000
local PREVIEW_BYTES = 2 * 1024 * 1024

-- While it is open:
--   search, pinned, open, preview   its windows, each { window, buffer }; no preview in a narrow Neovim
--   rows       the files in both panels from top to bottom: { panel, line, name, path, place, info }
--   selected   the number of the row with the cursor. In a panel without files there is no row with this number.
--   panel      the panel with the cursor, "pinned" or "open"
--   query      the text in the search field
--   current_file, previous_window   from before it was opened
--   floating_window   the one it was opened from, such as Claude's, if any
local ui

---------------------------------------------------------------- files

-- When a file was last used. After a session restore (lua/resession/extensions/file_order.lua), files that you did not
-- visit since then keep their order from before, below the visited ones.
local function is_used_before(a, b)
  local function values(info)
    local restored = vim.b[info.bufnr].user_restored
    if restored and info.lastused <= restored.time then return 0, -restored.place end
    return info.lastused, 0
  end
  local time_a, place_a = values(a)
  local time_b, place_b = values(b)
  if time_a ~= time_b then return time_a > time_b end
  if place_a ~= place_b then return place_a > place_b end
  return a.bufnr < b.bufnr
end

-- The open files, the last used one first. "first" is a buffer that goes before all others.
function M.open_files(first)
  local files = vim.tbl_filter(function(info)
    if vim.bo[info.bufnr].buftype ~= "" then return false end
    return info.name ~= "" or info.changed == 1
  end, vim.fn.getbufinfo { buflisted = 1 })
  table.sort(files, function(a, b)
    if (a.bufnr == first) ~= (b.bufnr == first) then return a.bufnr == first end
    return is_used_before(a, b)
  end)
  return files
end

local function pins() return require("harpoon"):list() end

local function save_pins() require("harpoon"):sync() end

-- Harpoon stores paths relative to the current folder
local function full_path(pin) return vim.fs.normalize(vim.fn.fnamemodify(pin.value, ":p")) end

local function pinned_place(path)
  for place = 1, pins():length() do
    local pin = pins():get(place)
    if pin and full_path(pin) == path then return place end
  end
end

function M.pin(bufnr)
  local name = vim.api.nvim_buf_get_name(bufnr)
  if vim.bo[bufnr].buftype ~= "" or name == "" then
    vim.notify("There is no file here to pin", vim.log.levels.WARN)
    return false
  end
  if not pinned_place(vim.fs.normalize(name)) then
    local position = vim.api.nvim_buf_get_mark(bufnr, '"')
    if bufnr == vim.api.nvim_get_current_buf() then position = vim.api.nvim_win_get_cursor(0) end
    pins():add {
      value = vim.fn.fnamemodify(name, ":."),
      context = { row = math.max(1, position[1]), col = position[2] },
    }
    save_pins()
  end
  return true
end

-- The pins after it move up, so that there is no unused number
local function unpin(place)
  local harpoon_list = pins()
  for index = place, harpoon_list:length() - 1 do
    harpoon_list.items[index] = harpoon_list.items[index + 1]
  end
  harpoon_list:remove_at(harpoon_list:length())
  save_pins()
end

function M.open_pin(place)
  if not pins():get(place) then
    vim.notify("Nothing is pinned as number " .. place)
    return
  end
  pins():select(place)
end

---------------------------------------------------------------- contents

-- The files that match the search, for each panel, and the one that matches best
local function find_rows()
  local open = M.open_files(ui.current_file)
  local open_by_path = {}
  for _, info in ipairs(open) do
    if info.name ~= "" then open_by_path[vim.fs.normalize(info.name)] = info end
  end

  local rows, is_pinned = {}, {}
  local function add(row)
    row.name = row.path and vim.fn.fnamemodify(row.path, ":~:.") or "[No Name]"
    table.insert(rows, row)
  end
  for place = 1, pins():length() do
    local pin = pins():get(place)
    if pin then
      local path = full_path(pin)
      is_pinned[path] = true
      add { panel = "pinned", place = place, path = path, info = open_by_path[path] }
    end
  end
  for _, info in ipairs(open) do
    local path = info.name ~= "" and vim.fs.normalize(info.name) or nil
    if not (path and is_pinned[path]) then add { panel = "open", path = path, info = info } end
  end
  if ui.query == "" then return rows end

  for number, row in ipairs(rows) do
    row.number = number
  end
  local matches, positions = unpack(vim.fn.matchfuzzypos(rows, ui.query, { key = "name" }))
  local best = matches[1] and matches[1].number
  for index, match in ipairs(matches) do
    rows[match.number].positions = positions[index]
  end
  rows = vim.tbl_filter(function(row) return row.positions ~= nil end, rows)
  for index, row in ipairs(rows) do
    if row.number == best then return rows, index end
  end
  return rows
end

---------------------------------------------------------------- windows

-- Room for all windows without their borders. The panels are on the left, the preview on the right.
local function find_layout(pinned_count)
  local total_width = math.max(24, math.min(vim.o.columns - 2, math.floor(vim.o.columns * 0.9)))
  local total_height = math.max(9, math.min(vim.o.lines - 3, math.floor(vim.o.lines * 0.8)))
  local top = math.max(0, math.floor((vim.o.lines - 1 - total_height) / 2))
  local left = math.max(0, math.floor((vim.o.columns - total_width) / 2))
  local has_preview = total_width >= 90
  local panel_width = has_preview and math.floor(total_width * 0.4) or total_width

  local for_panels = total_height - 3 - 4 -- without the search field and the borders of both panels
  local pinned_height = math.max(1, math.min(pinned_count, math.floor(for_panels / 2)))
  local layout = {
    search = { row = top, col = left, width = panel_width - 2, height = 1 },
    pinned = { row = top + 3, col = left, width = panel_width - 2, height = pinned_height },
    open = {
      row = top + 5 + pinned_height,
      col = left,
      width = panel_width - 2,
      height = math.max(1, for_panels - pinned_height),
    },
  }
  if has_preview then
    layout.preview =
      { row = top, col = left + panel_width, width = total_width - panel_width - 2, height = total_height - 2 }
  end
  return layout
end

-- Colors of other groups without their background, which is meant for other places
local function set_colors()
  for name, group in pairs {
    UserFilesNumber = "LineNr",
    UserFilesCurrent = "CursorLineNr",
    UserFilesUnsaved = "DiagnosticWarn",
    UserFilesHint = "Comment",
    UserFilesActive = "MatchParen",
  } do
    local color = vim.api.nvim_get_hl(0, { name = group, link = false })
    vim.api.nvim_set_hl(0, name, { fg = color.fg, bold = color.bold })
  end
end

local function show_window(name, place, options)
  local config = vim.tbl_extend("error", { relative = "editor", border = "single" }, place, options)
  local part = ui[name]
  if part then
    vim.api.nvim_win_set_config(part.window, config)
    return
  end
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.bo[buffer].bufhidden = "wipe"
  config.style = "minimal"
  local window = vim.api.nvim_open_win(buffer, false, config)
  vim.wo[window].wrap = false
  ui[name] = { window = window, buffer = buffer }
end

-- Starts with "…" when it is too long, because the end of a path says the most. Also returns how many characters are gone.
local function shorten(text, width)
  local length, removed = vim.fn.strchars(text), 0
  if vim.api.nvim_strwidth(text) <= width then return text, 0 end
  local rest = text
  while removed < length and vim.api.nvim_strwidth(rest) >= width do
    removed = removed + 1
    rest = vim.fn.strcharpart(text, removed)
  end
  return "…" .. rest, removed - 1
end

local function draw_panel(name, width, empty_text)
  local buffer = ui[name].buffer
  local lines, highlights = {}, {}
  local function add_highlight(first, last, group) table.insert(highlights, { #lines - 1, first, last, group }) end

  for _, row in ipairs(ui.rows) do
    if row.panel == name then
      local icon, icon_color = require("mini.icons").get("file", row.path or "")
      local number = row.place and ("%2d  "):format(row.place) or " "
      local before = number .. icon .. "  "
      local text, removed = shorten(row.name, width - vim.api.nvim_strwidth(before) - 3)
      local is_unsaved = row.info and row.info.changed == 1
      table.insert(lines, before .. text .. (is_unsaved and "  ●" or ""))
      row.line = #lines

      add_highlight(0, #number, "UserFilesNumber")
      add_highlight(#number, #number + #icon, icon_color)
      if row.info and row.info.bufnr == ui.current_file then
        add_highlight(#before, #before + #text, "UserFilesCurrent")
      end
      if is_unsaved then add_highlight(#before + #text, #lines[#lines], "UserFilesUnsaved") end
      for _, position in ipairs(row.positions or {}) do
        local place = position - removed
        if place >= (removed > 0 and 1 or 0) then
          local first = #before + vim.fn.byteidx(text, place)
          add_highlight(first, #before + vim.fn.byteidx(text, place + 1), "SnacksPickerMatch")
        end
      end
    end
  end
  if #lines == 0 then
    table.insert(lines, " " .. empty_text)
    add_highlight(0, #lines[1], "UserFilesHint")
  end

  vim.bo[buffer].modifiable = true
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
  vim.bo[buffer].modifiable = false
  vim.api.nvim_buf_clear_namespace(buffer, marks, 0, -1)
  for _, highlight in ipairs(highlights) do
    local line, first, last, group = unpack(highlight)
    vim.api.nvim_buf_set_extmark(buffer, marks, line, first, { end_col = last, hl_group = group })
  end
end

-- A copy of the text, because showing the file itself would count as using it, and change the order of the files
local function draw_preview()
  if not ui.preview then return end
  local row = ui.rows[ui.selected]
  local buffer, window = ui.preview.buffer, ui.preview.window
  local bufnr = row and row.info and row.info.bufnr
  local is_loaded = bufnr and vim.api.nvim_buf_is_loaded(bufnr)
  local lines, line, message = {}, 1, nil

  if not row then
    message = ""
  elseif is_loaded then
    lines = vim.api.nvim_buf_get_lines(bufnr, 0, PREVIEW_LINES, false)
    local file_window = vim.fn.win_findbuf(bufnr)[1]
    line = file_window and vim.api.nvim_win_get_cursor(file_window)[1] or vim.api.nvim_buf_get_mark(bufnr, '"')[1]
  elseif vim.fn.filereadable(row.path) == 0 then
    message = "This file does not exist"
  elseif vim.fn.getfsize(row.path) > PREVIEW_BYTES then
    message = "This file is too large for a preview"
  else
    lines = vim.fn.readfile(row.path, "", PREVIEW_LINES)
    if table.concat(lines, "", 1, math.min(#lines, 20)):find "\n" then message = "This is not a text file" end
    if row.place then line = pins():get(row.place).context.row end
  end

  vim.treesitter.stop(buffer)
  vim.bo[buffer].syntax = ""
  vim.bo[buffer].modifiable = true
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, message and { "", "  " .. message } or lines)
  vim.bo[buffer].modifiable = false
  vim.wo[window].number = message == nil
  vim.wo[window].cursorline = message == nil
  vim.api.nvim_win_set_config(window, { title = row and (" %s "):format(row.name) or "" })
  if message then return end

  if is_loaded then vim.bo[buffer].tabstop = vim.bo[bufnr].tabstop end
  -- Only the colors: setting 'filetype' would also start a language server
  local filetype = is_loaded and vim.bo[bufnr].filetype or vim.filetype.match { filename = row.path, contents = lines }
  if filetype and filetype ~= "" then
    local language = vim.treesitter.language.get_lang(filetype) or filetype
    if not pcall(vim.treesitter.start, buffer, language) then vim.bo[buffer].syntax = filetype end
  end
  vim.api.nvim_win_set_cursor(window, { math.max(1, math.min(line, #lines)), 0 })
  vim.api.nvim_win_call(window, function() vim.cmd "normal! zz" end)
end

local function is_searching() return vim.api.nvim_get_current_win() == ui.search.window end

-- Shows which file is selected, and in which panel. The cursor goes there too, except while you type a search.
local function show_selection()
  local row = ui.rows[ui.selected]
  local panel = row and row.panel or ui.panel
  ui.panel = panel
  for _, name in ipairs { "pinned", "open" } do
    local window = ui[name].window
    local is_active = name == panel
    vim.wo[window].cursorline = is_active and row ~= nil
    vim.wo[window].winhighlight = is_active and "FloatBorder:UserFilesActive" or ""
    vim.api.nvim_win_set_cursor(window, { is_active and row and row.line or 1, 0 })
  end
  if not is_searching() then vim.api.nvim_set_current_win(ui[panel].window) end
  draw_preview()
end

-- wanted: { path or bufnr } of the file to select, or { index }. Without it the best match, or the first file.
local function draw(wanted)
  local rows, best = find_rows()
  ui.rows = rows
  local pinned_count = #vim.tbl_filter(function(row) return row.panel == "pinned" end, rows)
  local layout = find_layout(pinned_count)
  if ui.preview and not layout.preview then
    vim.api.nvim_win_close(ui.preview.window, true)
    ui.preview = nil
  end
  show_window("search", layout.search, { title = " Search (/) " })
  show_window("pinned", layout.pinned, { title = " Pinned " })
  show_window("open", layout.open, { title = " Open ", footer = " ? keys " })
  if layout.preview then show_window("preview", layout.preview, {}) end

  draw_panel("pinned", layout.pinned.width, ui.query == "" and "a pins a file from Open" or "no match")
  draw_panel("open", layout.open.width, ui.query == "" and "no other files" or "no match")

  wanted = wanted or {}
  local selected = wanted.index or best or 1
  for index, row in ipairs(rows) do
    local is_buffer = wanted.bufnr and row.info and row.info.bufnr == wanted.bufnr
    if (wanted.path and row.path == wanted.path) or is_buffer then selected = index end
  end
  ui.selected = math.max(1, math.min(selected, #rows))
  show_selection()
end

---------------------------------------------------------------- actions

-- Goes back to where you were. For opening a file, a floating window closes, because it would cover the file.
local function close(is_opening)
  local closed = ui
  ui = nil
  if not closed then return end
  vim.api.nvim_del_augroup_by_name "user_file_list"
  if vim.fn.mode() == "i" then vim.cmd.stopinsert() end
  if vim.api.nvim_win_is_valid(closed.previous_window) then vim.api.nvim_set_current_win(closed.previous_window) end
  for _, name in ipairs { "help", "search", "pinned", "open", "preview" } do
    local part = closed[name]
    if part and vim.api.nvim_win_is_valid(part.window) then vim.api.nvim_win_close(part.window, true) end
  end
  -- Last, and from the file window: when the floating window closes, Neovim goes back to the window before it
  local floating = closed.floating_window
  if floating and vim.api.nvim_win_is_valid(floating) then
    if is_opening then
      vim.api.nvim_win_close(floating, false)
    else
      vim.api.nvim_set_current_win(floating)
    end
  end
end

local function open_selected(in_split)
  local row = ui.rows[ui.selected]
  if not row then return end
  close(true)
  if in_split then vim.cmd.vsplit() end
  if row.place then
    M.open_pin(row.place)
  else
    vim.api.nvim_set_current_buf(row.info.bufnr)
  end
end

local function toggle_pin()
  local row = ui.rows[ui.selected]
  if not row then return end
  if row.place then
    unpin(row.place)
  elseif not M.pin(row.info.bufnr) then
    return
  end
  draw { path = row.path, index = ui.selected }
end

local function close_file()
  local row = ui.rows[ui.selected]
  if not row then return end
  if not row.info then
    vim.notify "This file is not open. a unpins it."
    return
  end
  require("snacks").bufdelete(row.info.bufnr)
  if row.info.bufnr == ui.current_file and vim.api.nvim_win_is_valid(ui.previous_window) then
    ui.current_file = vim.api.nvim_win_get_buf(ui.previous_window)
  end
  draw { index = ui.selected }
end

local function move_pin(step)
  local row = ui.rows[ui.selected]
  if not row or not row.place then return end
  local items, other = pins().items, row.place + step
  if not items[other] then return end
  items[row.place], items[other] = items[other], items[row.place]
  save_pins()
  draw { path = row.path }
end

local function move_selection(step)
  if #ui.rows == 0 then return end
  ui.selected = math.max(1, math.min(#ui.rows, ui.selected + step * vim.v.count1))
  show_selection()
end

-- Goes to the first file of a panel. Without files, the number is one before or after all others, for j and k.
local function select_panel(name)
  ui.panel = name
  ui.selected = name == "pinned" and 0 or #ui.rows + 1
  for index, row in ipairs(ui.rows) do
    if row.panel == name then
      ui.selected = index
      break
    end
  end
  show_selection()
end

local function switch_panel() select_panel(ui.panel == "pinned" and "open" or "pinned") end

local function start_search()
  vim.api.nvim_set_current_win(ui.search.window)
  vim.cmd "startinsert!"
end

local function leave_search()
  if vim.fn.mode() == "i" then vim.cmd.stopinsert() end
  vim.api.nvim_set_current_win(ui[ui.panel].window)
end

local function clear_search()
  local row = ui.rows[ui.selected]
  ui.query = ""
  vim.api.nvim_buf_set_lines(ui.search.buffer, 0, -1, false, { "" })
  draw { path = row and row.path, bufnr = row and row.info and row.info.bufnr }
end

---------------------------------------------------------------- keys

local show_keys

-- { keys, what they do, function, names for the help }. The help window (?) shows these too.
local panel_keys = {
  { { "<CR>" }, "Open the file", function() open_selected() end, "Enter" },
  { { "<C-v>" }, "Open it in a split", function() open_selected(true) end, "Ctrl+V" },
  { { "a" }, "Pin or unpin the file", toggle_pin },
  { { "d", "<C-x>" }, "Close the file", close_file, "d" },
  { { "J" }, "Move a pinned file down", function() move_pin(1) end },
  { { "K" }, "Move a pinned file up", function() move_pin(-1) end },
  { { "j", "<Down>" }, "Next file", function() move_selection(1) end, "j" },
  { { "k", "<Up>" }, "Previous file", function() move_selection(-1) end, "k" },
  { { "<Tab>", "<S-Tab>" }, "Other panel", switch_panel, "Tab" },
  { { "/", "i" }, "Search", start_search, "/" },
  {
    { "<Esc>" },
    "Clear the search, or close",
    function()
      if ui.query == "" then return close() end
      clear_search()
    end,
    "Esc",
  },
  { { "q", "<Leader>hh", "<Leader>fb" }, "Close this window", function() close() end, "q" },
  { { "?" }, "Show or hide these keys", function() show_keys() end },
}

local search_keys = {
  { { "<CR>" }, "Open the selected file", function() open_selected() end, "Enter" },
  { { "<C-v>" }, "Open it in a split", function() open_selected(true) end, "Ctrl+V" },
  { { "<Down>", "<C-n>", "<C-j>" }, "Next file", function() move_selection(1) end, "Down  Ctrl+J" },
  { { "<Up>", "<C-p>", "<C-k>" }, "Previous file", function() move_selection(-1) end, "Up  Ctrl+K" },
  { { "<Tab>" }, "To the panels, keeps the search", leave_search, "Tab" },
  { { "<C-x>" }, "Close the selected file", close_file, "Ctrl+X" },
  {
    { "<Esc>" },
    "Back to the panels",
    function()
      leave_search()
      clear_search()
    end,
    "Esc",
  },
}

local general_keys = {
  { "Space h h", "Show this window (also Space f b)" },
  { "Space h a", "Pin the current file" },
  { "Space 1 to 4", "Open a pinned file" },
}

show_keys = function()
  local lines = {}
  local function add(names, description) table.insert(lines, ("  %-14s%s"):format(names, description)) end
  local function add_keys(title, keys)
    table.insert(lines, " " .. title)
    for _, key in ipairs(keys) do
      add(key[4] or key[1][1], key[2])
      if key[2] == "Open the file" then add("1 to 4", "Open that pinned file") end
    end
  end
  add_keys("In the panels", panel_keys)
  add_keys("While you type a search", search_keys)
  table.insert(lines, " Anywhere")
  for _, key in ipairs(general_keys) do
    add(key[1], key[2])
  end

  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
  for number, line in ipairs(lines) do
    local is_title = line:find "^ %S" ~= nil
    vim.api.nvim_buf_set_extmark(buffer, marks, number - 1, 0, {
      end_col = is_title and #line or math.min(#line, 16),
      hl_group = is_title and "Title" or "Special",
    })
  end
  vim.bo[buffer].modifiable = false
  vim.bo[buffer].bufhidden = "wipe"
  local width, height = math.min(52, vim.o.columns - 2), math.min(#lines, vim.o.lines - 4)
  local window = vim.api.nvim_open_win(buffer, false, {
    relative = "editor",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2) - 1),
    style = "minimal",
    border = "single",
    title = " Keys ",
    zindex = 60, -- above the other windows
  })
  ui.help = { window = window, buffer = buffer }
  vim.api.nvim_set_current_win(window)
  local function hide()
    ui.help = nil
    show_selection()
    vim.api.nvim_win_close(window, true)
  end
  for _, key in ipairs { "?", "q", "<Esc>" } do
    vim.keymap.set("n", key, hide, { buffer = buffer, nowait = true, desc = "Back to the files" })
  end
end

local function set_keys(name, mode, keys)
  for _, key in ipairs(keys) do
    for _, lhs in ipairs(key[1]) do
      -- Not at once for the keys after Space, which are longer
      local options = { buffer = ui[name].buffer, nowait = not lhs:find "^<Leader>", desc = key[2] }
      vim.keymap.set(mode, lhs, key[3], options)
    end
  end
end

---------------------------------------------------------------- open

local function is_own_window(window)
  for _, name in ipairs { "search", "pinned", "open", "preview", "help" } do
    if ui[name] and ui[name].window == window then return true end
  end
  return false
end

local function watch()
  local group = vim.api.nvim_create_augroup("user_file_list", { clear = true })
  vim.api.nvim_create_autocmd({ "TextChangedI", "TextChanged" }, {
    group = group,
    buffer = ui.search.buffer,
    callback = function()
      local query = vim.trim(vim.api.nvim_buf_get_lines(ui.search.buffer, 0, 1, false)[1] or "")
      if query == ui.query then return end
      ui.query = query
      draw()
    end,
  })
  -- The cursor also moves with a mouse click, G and so on
  for _, name in ipairs { "pinned", "open" } do
    vim.api.nvim_create_autocmd("CursorMoved", {
      group = group,
      buffer = ui[name].buffer,
      callback = function()
        local line = vim.api.nvim_win_get_cursor(ui[name].window)[1]
        for index, row in ipairs(ui.rows) do
          if row.panel == name and row.line == line then
            if index ~= ui.selected then
              ui.selected = index
              show_selection()
            end
            return
          end
        end
        if ui.panel ~= name then select_panel(name) end
      end,
    })
  end
  -- A mouse click while you type a search would keep insert mode, and only the search field can be changed
  vim.api.nvim_create_autocmd("WinEnter", {
    group = group,
    callback = function()
      if ui and not is_searching() and vim.fn.mode() == "i" then vim.cmd.stopinsert() end
    end,
  })
  vim.api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function() draw { index = ui.selected } end,
  })
  -- Everything closes when you go to another window, or close one of these with :q
  vim.api.nvim_create_autocmd({ "WinEnter", "WinClosed" }, {
    group = group,
    callback = vim.schedule_wrap(function()
      if not ui then return end
      local is_complete = vim
        .iter({ "search", "pinned", "open" })
        :all(function(name) return vim.api.nvim_win_is_valid(ui[name].window) end)
      local window = vim.api.nvim_get_current_win()
      if is_complete and is_own_window(window) then return end
      if not is_own_window(window) then
        ui.previous_window, ui.floating_window = window, nil
      end
      close()
    end),
  })
end

-- The window that a file opens in: this one, or from a floating window, such as Claude's, one below it
local function find_file_window()
  local function is_floating(window) return vim.api.nvim_win_get_config(window).relative ~= "" end
  local current = vim.api.nvim_get_current_win()
  if not is_floating(current) then return current end
  local windows = vim.tbl_filter(function(window) return not is_floating(window) end, vim.api.nvim_tabpage_list_wins(0))
  for _, window in ipairs(windows) do
    if vim.bo[vim.api.nvim_win_get_buf(window)].buftype == "" then return window end
  end
  return windows[1]
end

function M.toggle()
  if ui then return close() end
  local window = find_file_window()
  local current_file = vim.api.nvim_win_get_buf(window)
  ui = { query = "", rows = {}, panel = "open", current_file = current_file, previous_window = window }
  if vim.api.nvim_get_current_win() ~= window then ui.floating_window = vim.api.nvim_get_current_win() end
  if #find_rows() == 0 then
    ui = nil
    vim.notify "No files are open or pinned"
    return
  end
  set_colors()
  draw { bufnr = current_file }

  vim.b[ui.search.buffer].completion = false
  for _, name in ipairs { "pinned", "open" } do
    set_keys(name, "n", panel_keys)
    for place = 1, 4 do
      vim.keymap.set("n", tostring(place), function()
        close(true)
        M.open_pin(place)
      end, { buffer = ui[name].buffer, nowait = true, desc = "Open pinned file " .. place })
    end
  end
  set_keys("search", { "n", "i" }, search_keys)
  watch()
end

return M
