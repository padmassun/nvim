-- The list of changed files on the right of a review diff. Each diff has its own tab page, so every
-- one of them gets this window, which makes the list stay in view.

local M = {}

local WIDTH = 38
local marks = vim.api.nvim_create_namespace "user_claude_sidebar"

local sidebar -- the one of the open review: { buffer, window, items, path, list }

M.status_letters = { new = { "A", "Added" }, changed = { "M", "Changed" }, deleted = { "D", "Removed" } }

local function is_open()
  return sidebar ~= nil and vim.api.nvim_buf_is_valid(sidebar.buffer) and vim.api.nvim_win_is_valid(sidebar.window)
end

-- Draws the list again, and puts the cursor on the file of the open diff
function M.refresh()
  if not is_open() then return end
  sidebar.items = sidebar.list()
  local lines, highlights, current_line = {}, {}, nil
  for index, item in ipairs(sidebar.items) do
    local letter, highlight = unpack(M.status_letters[item.status])
    local folder = vim.fn.fnamemodify(item.name, ":h")
    local name = vim.fn.fnamemodify(item.name, ":t")
    local start = ("%s %s "):format(item.path == sidebar.path and "▶" or " ", letter)
    local added, removed = ("+%d"):format(item.added), ("-%d"):format(item.removed)
    local line = start .. name .. "  " .. added .. " " .. removed
    local added_at = #start + #name + 2
    table.insert(highlights, { index - 1, #start - 2, #start - 1, highlight })
    table.insert(highlights, { index - 1, added_at, added_at + #added, "Added" })
    table.insert(highlights, { index - 1, added_at + #added + 1, #line, "Removed" })
    if folder ~= "." then
      table.insert(highlights, { index - 1, #line + 2, #line + 2 + #folder, "Comment" })
      line = line .. "  " .. folder
    end
    lines[index] = line
    if item.path == sidebar.path then current_line = index end
  end

  vim.bo[sidebar.buffer].modifiable = true
  vim.api.nvim_buf_set_lines(sidebar.buffer, 0, -1, false, lines)
  vim.bo[sidebar.buffer].modifiable = false
  vim.api.nvim_buf_clear_namespace(sidebar.buffer, marks, 0, -1)
  for _, mark in ipairs(highlights) do
    local row, first, last, highlight = unpack(mark)
    vim.api.nvim_buf_set_extmark(sidebar.buffer, marks, row, first, { end_col = last, hl_group = highlight })
  end
  if current_line then vim.api.nvim_win_set_cursor(sidebar.window, { current_line, 0 }) end
end

-- The file under the cursor, when the cursor is in the list
function M.path()
  if not is_open() or vim.api.nvim_get_current_win() ~= sidebar.window then return nil end
  local item = sidebar.items[vim.api.nvim_win_get_cursor(sidebar.window)[1]]
  return item and item.path
end

-- Moves to the list of this tab page. Returns false when it has none.
function M.focus()
  if not is_open() or vim.api.nvim_win_get_tabpage(sidebar.window) ~= vim.api.nvim_get_current_tabpage() then
    return false
  end
  vim.api.nvim_set_current_win(sidebar.window)
  return true
end

-- options:
--   title     what is listed
--   label     for the right end of the title bar, in its format
--   path      the file of the diff in this tab page
--   list()    the items: { path, name, status, added, removed, change }
--   actions   by key: { function(change or nil), description }
function M.open(options)
  local previous_window = vim.api.nvim_get_current_win()
  vim.cmd(("botright %dvsplit"):format(WIDTH))
  local window = vim.api.nvim_get_current_win()
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_win_set_buf(window, buffer)
  vim.bo[buffer].bufhidden = "wipe"
  vim.bo[buffer].filetype = "claude-review-files"
  local window_options = {
    number = false,
    relativenumber = false,
    signcolumn = "no",
    foldcolumn = "0",
    wrap = false,
    cursorline = true,
    winfixwidth = true,
    winbar = "%< " .. options.title .. " (? keys)%=" .. options.label,
  }
  for name, value in pairs(window_options) do
    vim.api.nvim_set_option_value(name, value, { win = window, scope = "local" })
  end

  sidebar = { buffer = buffer, window = window, path = options.path, list = options.list }
  for key, action in pairs(options.actions) do
    vim.keymap.set("n", key, function()
      local item = sidebar.items[vim.api.nvim_win_get_cursor(0)[1]]
      action[1](item and item.change)
    end, { buffer = buffer, nowait = true, desc = action[2] })
  end
  vim.keymap.set("n", "?", function()
    local keys = {}
    for _, key in ipairs { "a", "s", "d", "r", "A", "S", "D", "R", "u", "<CR>", "q" } do
      local action = options.actions[key]
      if action then table.insert(keys, { { key }, action[2], nil, key == "<CR>" and "Enter" or nil }) end
    end
    require("user.panels").set_colors()
    require("user.panels").show_keys({}, { { "Files", keys } }, function()
      if vim.api.nvim_win_is_valid(window) then vim.api.nvim_set_current_win(window) end
    end)
  end, { buffer = buffer, nowait = true, desc = "Show the keys" })

  M.refresh()
  vim.cmd "wincmd =" -- the two sides get the same width again
  vim.api.nvim_set_current_win(previous_window)
end

return M
