-- The path of the file that a list, a box or a diff shows, for the line at the bottom (lua/plugins/statusline.lua).
-- Their own titles have only the name, or a path that is cut off.

local M = {}

-- The selected file of a list of snacks.nvim. Those of answer_list.lua give it as "path".
local function path_in_list(picker)
  local item = picker:current()
  if not item then return nil end
  if type(item.path) == "string" then return item.path end
  return type(item.file) == "string" and require("snacks").picker.util.path(item) or nil
end

local function path_of_window(window)
  if not window or not vim.api.nvim_win_is_valid(window) then return nil end
  local buffer = vim.api.nvim_win_get_buf(window)
  local name = vim.api.nvim_buf_get_name(buffer)
  return vim.bo[buffer].buftype == "" and name ~= "" and name or nil
end

-- Returns nil in a normal window. For a floating window without a file, such as Claude's, it is the file behind it.
local function find_path()
  local window = vim.api.nvim_get_current_win()
  local picker = package.loaded["snacks.picker"] and require("snacks").picker.get()[1]
  local places, diff_view = package.loaded["user.code_places"], package.loaded["user.claude_diff_view"]
  local path = picker and path_in_list(picker) or places and places.path() or diff_view and diff_view.path()
  if path then return path end
  if picker then return path_of_window(picker.main) end
  if vim.api.nvim_win_get_config(window).relative == "" then return nil end
  return path_of_window(window) or path_of_window(vim.fn.win_getid(vim.fn.winnr "#"))
end

function M.is_shown() return find_path() ~= nil end

-- "%" is a special character in the status line, so it is doubled
function M.component() return (vim.fn.fnamemodify(find_path() or "", ":~"):gsub("%%", "%%%%")) end

-- After another item is selected, which the status line does not notice by itself
function M.refresh()
  local lualine = package.loaded["lualine"]
  if lualine then lualine.refresh { place = { "statusline" } } end
end

return M
