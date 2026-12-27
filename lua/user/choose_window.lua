-- Go to a window by the letter that window-picker shows on it. Unlike the plugin's own choice of windows, this offers
-- the file tree and terminals too, and leaves out windows that lie completely under another one: the two sides of
-- Claude's diff, when it shows them as one.

local MESSAGES = { notify = true, snacks_notif = true }

local function area_of(window)
  local position = vim.api.nvim_win_get_position(window)
  local height, width = vim.api.nvim_win_get_height(window), vim.api.nvim_win_get_width(window)
  return { top = position[1], left = position[2], bottom = position[1] + height, right = position[2] + width }
end

local function is_covered(window, floating_windows)
  local area = area_of(window)
  return vim.iter(floating_windows):any(function(other)
    local cover = area_of(other)
    return other ~= window
      and cover.top <= area.top
      and cover.left <= area.left
      and cover.bottom >= area.bottom
      and cover.right >= area.right
  end)
end

return function()
  -- The letters would be behind the lists of snacks, such as <Leader>fb. Tab goes to their preview.
  if vim.bo.filetype:find "^snacks_picker_" or vim.w.snacks_picker_preview then return end
  local windows = vim.tbl_filter(function(window)
    local filetype = vim.bo[vim.api.nvim_win_get_buf(window)].filetype
    return vim.api.nvim_win_get_config(window).focusable and not MESSAGES[filetype]
  end, vim.api.nvim_tabpage_list_wins(0))
  local floating = vim.tbl_filter(
    function(window) return vim.api.nvim_win_get_config(window).relative ~= "" end,
    windows
  )
  local current = vim.api.nvim_get_current_win()
  local choices = vim.tbl_filter(
    function(window) return window ~= current and not is_covered(window, floating) end,
    windows
  )
  if #choices == 0 then return end
  local window = require("window-picker").pick_window { filter_func = function() return choices end }
  if window then vim.api.nvim_set_current_win(window) end
end
