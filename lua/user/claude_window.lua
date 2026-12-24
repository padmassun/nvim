-- Keeps Claude's floating window in the tab page that you are in.
--
-- Hiding Claude keeps its window in the tab page where it was opened, so showing it from another tab
-- page, such as the diff of a review, would jump away from there. Without that window,
-- claudecode.nvim makes a new one in the current tab page. Claude itself keeps running.

local M = {}

-- Closes Claude's floating windows in the other tab pages, or only the hidden ones
function M.close_in_other_tabs(only_hidden)
  local terminal = package.loaded["claudecode.terminal"]
  local bufnr = terminal and terminal.get_active_terminal_bufnr()
  if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then return end
  local current_tab = vim.api.nvim_get_current_tabpage()
  for _, window in ipairs(vim.fn.win_findbuf(bufnr)) do
    local config = vim.api.nvim_win_get_config(window)
    local is_elsewhere = vim.api.nvim_win_get_tabpage(window) ~= current_tab
    if is_elsewhere and config.relative ~= "" and (config.hide or not only_hidden) then
      pcall(vim.api.nvim_win_close, window, true)
    end
  end
end

function M.setup()
  vim.api.nvim_create_autocmd("TabEnter", {
    group = vim.api.nvim_create_augroup("user_claude_window", { clear = true }),
    callback = function() M.close_in_other_tabs(true) end,
  })
end

return M
