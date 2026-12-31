-- The files that the Markdown page (markdown_page.lua) may show: the folder of its file tree, and what is in it.
-- All paths have "/" between the names, also on Windows.

local M = {}

local SKIPPED_FOLDERS = { node_modules = true, __pycache__ = true }

-- Without symbolic links and "..". Nil when there is no such file.
function M.real_path(path)
  local real = vim.uv.fs_realpath(path)
  return real and vim.fs.normalize(real) or nil
end

function M.is_markdown(path)
  local ending = path:lower():match "%.([^./]+)$"
  return ending == "md" or ending == "markdown"
end

-- Both are real paths
function M.is_inside(path, folder)
  if vim.fn.has "win32" == 1 then
    path, folder = path:lower(), folder:lower()
  end
  local start = folder:sub(-1) == "/" and folder or folder .. "/"
  return path == folder or path:sub(1, #start) == start
end

-- Neovim's folder. For a file outside it: its Git project, or else its own folder.
function M.folder_for(file)
  local current = M.real_path(vim.fn.getcwd())
  if current and M.is_inside(file, current) then return current end
  return M.real_path(vim.fs.root(file, ".git") or vim.fs.dirname(file))
end

-- The folders and Markdown files directly in a folder, as { name, path, is_folder }. Not what is below them: a project
-- can be large, or on a slow network drive.
function M.list(folder)
  local entries = {}
  for name, kind in vim.fs.dir(folder) do
    local path = vim.fs.joinpath(folder, name)
    if kind == "link" or kind == "unknown" then
      local target = vim.uv.fs_stat(path)
      kind = target and target.type
    end
    local is_folder = kind == "directory"
    local is_shown = is_folder and not SKIPPED_FOLDERS[name] or kind == "file" and M.is_markdown(name)
    if is_shown and name:sub(1, 1) ~= "." then
      table.insert(entries, { name = name, path = path, is_folder = is_folder })
    end
  end
  table.sort(entries, function(a, b)
    if a.is_folder ~= b.is_folder then return a.is_folder end
    if a.name:lower() ~= b.name:lower() then return a.name:lower() < b.name:lower() end
    return a.name < b.name
  end)
  return entries
end

return M
