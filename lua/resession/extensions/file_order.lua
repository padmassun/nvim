-- For resession.nvim (lua/plugins/session.lua): keeps the order in which the files were last used, for the list of
-- open files (lua/user/file_list.lua). Neovim itself forgets it when it closes.

local M = {}

function M.on_save()
  local names = {}
  for _, info in ipairs(require("user.file_list").open_files(vim.api.nvim_get_current_buf())) do
    if info.name ~= "" then table.insert(names, info.name) end
  end
  return names
end

function M.on_post_load(names)
  for place, name in ipairs(names) do
    local bufnr = vim.fn.bufnr(vim.fn.escape(name, "[]*?{}\\,"))
    if bufnr ~= -1 then vim.b[bufnr].user_restored = { place = place, time = os.time() } end
  end
end

return M
