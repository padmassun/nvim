-- Claude's status line, also shown in Neovim's. The status line command of Claude Code (claude/statusline.py, or your
-- own) writes it to the file that CLAUDE_NVIM_STATUS_FILE names.

local M = {}

local cache_folder = vim.fn.stdpath "cache"

-- For the Claude of this Neovim (lua/plugins/claude.lua)
M.file = ("%s/claude-status-%d.txt"):format(cache_folder, vim.fn.getpid())
-- For the Claude in tmux that all Neovims share (claude_shared.lua)
M.shared_file = cache_folder .. "/claude-status-shared.txt"

local SHARED_SECONDS = 3600 -- after this time without news, that Claude is probably closed
local ROOM_FOR_THE_REST = 60 -- columns for the mode, branch, file and position

local status = ""

local function read_status()
  local path = M.file
  local shared = vim.env.TMUX and not vim.uv.fs_stat(path) and vim.uv.fs_stat(M.shared_file)
  if shared and os.time() - shared.mtime.sec < SHARED_SECONDS then path = M.shared_file end
  local file = io.open(path)
  if not file then return "" end
  local text = file:read "*a"
  file:close()
  return vim.trim(text)
end

-- In a narrow Neovim without the reset times, and in a very narrow one nothing
function M.component()
  local room = vim.o.columns - ROOM_FOR_THE_REST
  local text = status
  if vim.api.nvim_strwidth(text) > room then text = text:gsub(" %([^)]*%d:%d%d[^)]*%)", "") end
  if vim.api.nvim_strwidth(text) > room then return "" end
  return (text:gsub("%%", "%%%%")) -- lualine reads "%" as a special character, so it has to be doubled
end

function M.start_reading()
  vim.uv.new_timer():start(2000, 2000, vim.schedule_wrap(function() status = read_status() end))
  vim.api.nvim_create_autocmd("VimLeavePre", { callback = function() os.remove(M.file) end })
  -- After this Claude is closed, show the shared one again. Later, because Claude may still write the file at its end.
  vim.api.nvim_create_autocmd("TermClose", {
    callback = function(event)
      if not event.match:find "//%d+:%S*claude" then return end -- the program, not its folder
      vim.defer_fn(function() os.remove(M.file) end, 1000)
    end,
  })
end

return M
