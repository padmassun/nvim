-- Markdown files that are too large for treesitter. It reads each paragraph and table cell as a text of its own: opening
-- a file of 1 MB took a second, and a Claude review of it could take minutes. Code has no such problem: a Python file of
-- 600 kB is fast. Files over 1.5 MB of any type get even less, see "bigfile" in lua/plugins/snacks.lua.

local M = {}

M.LARGEST_MARKDOWN_MB = 0.5 -- also for render-markdown.nvim (lua/plugins/markdown.lua)

function M.is_too_large(bufnr)
  if vim.bo[bufnr].filetype ~= "markdown" then return false end
  local bytes = vim.api.nvim_buf_get_offset(bufnr, vim.api.nvim_buf_line_count(bufnr))
  return bytes > M.LARGEST_MARKDOWN_MB * 1024 * 1024
end

-- These files get the simple colors of Neovim. Its own Markdown settings and some plugins start treesitter too, so this
-- stands in front of the function that all of them use.
function M.setup()
  local start = vim.treesitter.start
  vim.treesitter.start = function(bufnr, language)
    bufnr = (bufnr == nil or bufnr == 0) and vim.api.nvim_get_current_buf() or bufnr
    if not M.is_too_large(bufnr) then return start(bufnr, language) end
    -- The indent lines look for the block around the cursor with treesitter as well
    vim.b[bufnr].snacks_indent, vim.b[bufnr].snacks_scope = false, false
    vim.schedule(function()
      if vim.api.nvim_buf_is_valid(bufnr) then vim.bo[bufnr].syntax = "markdown" end
    end)
  end
end

return M
