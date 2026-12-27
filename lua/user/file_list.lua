-- The pinned files, which harpoon keeps, and the other open files, in one list with a search and a preview
-- (answer_list.lua). Opened with <Leader>hh or <Leader>fb.

local M = {}

local PREVIEW_LINES = 5000
local PREVIEW_BYTES = 2 * 1024 * 1024

local picker -- the open list, also after it was closed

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

local function save_pins()
  require("harpoon"):sync()
  local tree = package.loaded["neo-tree.sources.manager"]
  if tree then tree.redraw "filesystem" end -- it shows the pins too
end

-- Harpoon stores paths relative to the current folder
local function full_path(pin) return vim.fs.normalize(vim.fn.fnamemodify(pin.value, ":p")) end

local function pinned_place(path)
  for place = 1, pins():length() do
    local pin = pins():get(place)
    if pin and full_path(pin) == path then return place end
  end
end

local signs = { pinned = { "󰐃", "Function" }, open = { "", "Special" } }

-- For the file tree: the signs of a file, as { { sign, highlight }, ... }
function M.signs_of(path)
  local result = {}
  if pinned_place(vim.fs.normalize(path)) then table.insert(result, signs.pinned) end
  local bufnr = vim.fn.bufnr("^" .. vim.fn.escape(path, "\\*?[]{},") .. "$")
  if bufnr ~= -1 and vim.bo[bufnr].buflisted then table.insert(result, signs.open) end
  return result
end

-- The same for a folder: a pin when a pinned file is somewhere in it
function M.signs_of_folder(path)
  local start = vim.fs.normalize(path) .. "/"
  for place = 1, pins():length() do
    local pin = pins():get(place)
    if pin and vim.startswith(full_path(pin), start) then return { signs.pinned } end
  end
  return {}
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

-- For the file tree: the file does not have to be open
function M.toggle_pin_of(path)
  path = vim.fs.normalize(path)
  local name, place = vim.fs.basename(path), pinned_place(path)
  if place then
    unpin(place)
    vim.notify("Unpinned " .. name)
    return
  end
  local bufnr = require("user.panels").loaded_buffer(path)
  if not (bufnr and M.pin(bufnr)) then
    pins():add { value = vim.fn.fnamemodify(path, ":."), context = { row = 1, col = 0 } }
    save_pins()
  end
  vim.notify(("Pinned %s as number %d"):format(name, pinned_place(path)))
end

function M.open_pin(place)
  if not pins():get(place) then
    vim.notify("Nothing is pinned as number " .. place)
    return
  end
  pins():select(place)
end

---------------------------------------------------------------- list

-- The pinned files in their order, then the open ones with this buffer first
local function find_items(current)
  local open = M.open_files(current)
  local open_by_path = {}
  for _, info in ipairs(open) do
    if info.name ~= "" then open_by_path[vim.fs.normalize(info.name)] = info end
  end

  local items, is_pinned = {}, {}
  local function add(item)
    item.name = item.path and vim.fn.fnamemodify(item.path, ":~:.") or "[No Name]"
    item.text = item.name
    table.insert(items, item)
  end
  for place = 1, pins():length() do
    local pin = pins():get(place)
    if pin then
      local path = full_path(pin)
      is_pinned[path] = true
      add { place = place, path = path, info = open_by_path[path] }
    end
  end
  local last_pinned = items[#items]
  for _, info in ipairs(open) do
    local path = info.name ~= "" and vim.fs.normalize(info.name) or nil
    if not (path and is_pinned[path]) then add { path = path, info = info } end
  end
  if last_pinned and last_pinned ~= items[#items] then last_pinned.has_divider = true end
  return items
end

local function format(item, current, is_searching)
  local icon, icon_color = require("mini.icons").get("file", item.path or "")
  local is_current = item.info and item.info.bufnr == current
  local line = {
    { item.place and ("%2d "):format(item.place) or "   ", "PanelNumber" },
    { (item.place and signs.pinned[1] or " ") .. " ", signs.pinned[2] },
    { (item.info and signs.open[1] or " ") .. "  ", signs.open[2] },
    { icon .. "  ", icon_color },
    { item.name, is_current and "PanelCurrent" or nil, field = "text" },
    { item.info and item.info.changed == 1 and "  ●" or "", "PanelUnsaved" },
  }
  if item.has_divider and not is_searching then
    -- Only drawn below the line, so the cursor can't go to it. It is cut off at the border.
    table.insert(line, { col = 0, virt_lines = { { { " " .. ("─"):rep(vim.o.columns), "PanelNumber" } } } })
  end
  return line
end

-- A copy of the text, because showing the file itself would count as using it, and change the order of the files
local function preview(item)
  local bufnr = item.info and item.info.bufnr
  if bufnr and vim.api.nvim_buf_is_loaded(bufnr) then
    local window = vim.fn.win_findbuf(bufnr)[1]
    return {
      text = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, PREVIEW_LINES, false), "\n"),
      ft = vim.bo[bufnr].filetype,
      line = window and vim.api.nvim_win_get_cursor(window)[1] or vim.api.nvim_buf_get_mark(bufnr, '"')[1],
    }
  elseif vim.fn.filereadable(item.path) == 0 then
    return { text = "\n  This file does not exist" }
  elseif vim.fn.getfsize(item.path) > PREVIEW_BYTES then
    return { text = "\n  This file is too large for a preview" }
  end
  local lines = vim.fn.readfile(item.path, "", PREVIEW_LINES)
  if table.concat(lines, "", 1, math.min(#lines, 20)):find "\n" then return { text = "\n  This is not a text file" } end
  return {
    text = table.concat(lines, "\n"),
    ft = vim.filetype.match { filename = item.path, contents = lines } or "text",
    line = item.place and pins():get(item.place).context.row,
  }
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
  if picker and not picker.closed then return picker:close() end
  local window, opened_from = find_file_window(), vim.api.nvim_get_current_win()
  local current = vim.api.nvim_win_get_buf(window)
  if #find_items(current) == 0 then
    vim.notify "No files are open or pinned"
    return
  end

  local wanted = current -- the buffer or path to select. After other keys the cursor stays on its line.
  local is_opening = false

  -- For opening a file, a floating window such as Claude's closes, because it would cover the file
  local function open(item, close, in_split)
    is_opening = true
    close()
    vim.api.nvim_set_current_win(window)
    if opened_from ~= window and vim.api.nvim_win_get_config(opened_from).relative ~= "" then
      vim.api.nvim_win_close(opened_from, false)
    end
    if in_split then vim.cmd.vsplit() end
    if item.place then
      M.open_pin(item.place)
    else
      vim.api.nvim_set_current_buf(item.info.bufnr)
    end
  end

  local function toggle_pin(item)
    if not item then return end
    if item.place then
      unpin(item.place)
    else
      M.pin(item.info.bufnr)
    end
    wanted = item.path
  end

  local function close_file(item)
    if not item then return end
    if not item.info then
      vim.notify "This file is not open. a or p unpins it."
      return
    end
    require("snacks").bufdelete(item.info.bufnr)
    current = vim.api.nvim_win_get_buf(window)
  end

  local function move_pin(step)
    return function(item)
      if not item or not item.place then return end
      local pinned, other = pins().items, item.place + step
      if not pinned[other] then return end
      pinned[item.place], pinned[other] = pinned[other], pinned[item.place]
      save_pins()
      wanted = item.path
    end
  end

  local function close_list(_, close) close() end
  local keys = {
    { "a", "Pin or unpin the file", toggle_pin, label = "a  p" },
    { "p", "Pin or unpin the file", toggle_pin, label = false },
    { "d", "Close the file", close_file, label = "d  Ctrl+X" },
    { "<C-x>", "Close the file", close_file, in_search = true, label = false },
    { "J", "Move a pinned file down", move_pin(1) },
    { "K", "Move a pinned file up", move_pin(-1) },
    {
      "<C-v>",
      "Open it in a split",
      function(item, close)
        if item then open(item, close, true) end
      end,
      in_search = true,
      label = "Ctrl+V",
    },
    { "<Leader>hh", "Close this list", close_list, label = false },
    { "<Leader>fb", "Close this list", close_list, label = false },
  }
  for place = 1, 4 do
    table.insert(keys, {
      tostring(place),
      place == 1 and "Open that pinned file" or "Open pinned file " .. place,
      label = place == 1 and "1 to 4" or false,
      function(_, close)
        if pins():get(place) then
          open({ place = place }, close)
        else
          M.open_pin(place) -- says that there is none
        end
      end,
    })
  end

  require("user.panels").set_colors()
  picker = require("user.answer_list").open {
    title = "Pinned and open files",
    items = function() return find_items(current) end,
    format = function(item, list) return format(item, current, list.input.filter.pattern ~= "") end,
    preview = preview,
    open = open,
    keys = keys,
    signs = {
      { signs.pinned, "Pinned" },
      { signs.open, "Open in Neovim" },
      { { "●", "PanelUnsaved" }, "Not saved yet" },
    },
    selected = function(item)
      local is_wanted = wanted and (item.path == wanted or item.info ~= nil and item.info.bufnr == wanted)
      if is_wanted then wanted = nil end
      return is_wanted
    end,
    when_empty = function() vim.notify "No files are open or pinned" end,
    -- Without opening a file, back to where it was opened
    when_closed = function()
      if not is_opening and vim.api.nvim_win_is_valid(opened_from) then vim.api.nvim_set_current_win(opened_from) end
    end,
  }
end

return M
