-- <Leader>m shows a Markdown file in the browser as a page in the colors of Neovim, where you can fill in tables, tick boxes
-- and edit text. Neovim is the web server (web_server.lua). The page itself is in the folder "markdown": it
-- draws the text, and works out which lines an edit changes. Here those lines are replaced in the open file, and each
-- change in Neovim is sent to the page, also when it is not saved.

local tree = require "user.markdown_tree"

local M = {}

local SEND_DELAY = 40 -- in milliseconds, so that fast changes go together
-- This file is in lua/user, and the page beside "lua"
local this_file = vim.fs.normalize(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))
local page_folder = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(this_file))) .. "/markdown"

local ASSET_TYPES = {
  html = "text/html; charset=utf-8",
  js = "text/javascript; charset=utf-8",
  css = "text/css; charset=utf-8",
  woff2 = "font/woff2",
}
local PICTURE_TYPES = {
  png = "image/png",
  jpg = "image/jpeg",
  jpeg = "image/jpeg",
  gif = "image/gif",
  webp = "image/webp",
  bmp = "image/bmp",
  svg = "image/svg+xml",
}

local address -- http://localhost:port/word, once the server runs
local folders = {} -- the folders of the file trees. Nothing outside them is shown or changed.
local shortcuts = {} -- short addresses for the browser, see M.open
local is_chosen = {} -- by path: you answered "this file" or "a copy", or it is that copy

-- By path, for each file that a page shows:
--   buffer
--   pages       functions that send a message to a page, as keys
--   version     how many times it changed. The page waits for the version that an edit gives.
--   changes     not sent yet: { first, last, lines } counted from 0, or { all = true }
--   warning     for the page, once
--   on_disk     what the file was when Neovim read or wrote it, see disk_state()
local files = {}

local function notify(message, level) vim.notify(message, level or vim.log.levels.INFO, { title = "Markdown page" }) end

local function ending_of(path) return path:lower():match "%.([^./]+)$" end

---------------------------------------------------------------- messages to the pages

local function send_to_pages(file, message)
  for send in pairs(file.pages) do
    send(message)
  end
end

local function whole_text(file)
  return {
    kind = "text",
    version = file.version,
    lines = vim.api.nvim_buf_get_lines(file.buffer, 0, -1, false),
    must_ask = not is_chosen[file.path],
  }
end

-- Sends what changed since the last time
local function send_changes(file)
  local changes = file.changes
  file.changes = {}
  if #changes == 0 or not vim.api.nvim_buf_is_loaded(file.buffer) then return end
  if vim.iter(changes):any(function(change) return change.all end) then return send_to_pages(file, whole_text(file)) end
  send_to_pages(file, { kind = "changes", version = file.version, changes = changes })
end

local last_unsaved

-- The files with unsaved changes, for the top of the page and the dots in the tree
local function send_unsaved()
  local paths = {}
  for _, buffer in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(buffer)
    if vim.bo[buffer].modified and vim.bo[buffer].buftype == "" and tree.is_markdown(name) then
      table.insert(paths, tree.real_path(name) or vim.fs.normalize(name))
    end
  end
  if vim.deep_equal(paths, last_unsaved) then return end
  last_unsaved = paths
  for _, file in pairs(files) do
    send_to_pages(file, { kind = "unsaved", paths = paths })
  end
end

local function remember_change(file, change)
  file.version = file.version + 1
  table.insert(file.changes, change)
  if file.is_waiting then return end
  file.is_waiting = true
  vim.defer_fn(function()
    file.is_waiting = false
    send_changes(file)
    send_unsaved()
  end, SEND_DELAY)
end

---------------------------------------------------------------- the open files

local function disk_state(path)
  local stat = vim.uv.fs_stat(path)
  return stat and ("%d %d %d"):format(stat.mtime.sec, stat.mtime.nsec, stat.size)
end

-- When another Neovim has unsaved changes in the file, or crashed with them. They are in the first swap file, so this
-- Neovim has one with another name. A file that is only open there is no problem: saving checks what is on disk.
local function warning_of(buffer)
  local own_swap_file = vim.fn.swapname(buffer)
  if own_swap_file == "" or own_swap_file:find "%.swp$" then return nil end
  local info = vim.fn.swapinfo((own_swap_file:gsub("%.%w+$", ".swp")))
  if info.dirty ~= 1 then return nil end
  if info.pid == 0 then
    return "A Neovim that crashed had unsaved changes in this file. :recover in Neovim shows them."
  end
  return "This file is also open in another Neovim, with unsaved changes that are not on this page."
end

-- Loads the file without showing it
local function load_buffer(path)
  local buffer = vim.fn.bufadd(path)
  if vim.api.nvim_buf_is_loaded(buffer) then return buffer end
  -- "A": without the question about a swap file, which here would be an error
  local messages = vim.o.shortmess
  vim.opt.shortmess:append "A"
  local ok, reason = pcall(vim.fn.bufload, buffer)
  vim.o.shortmess = messages
  if not ok then error(reason, 0) end
  vim.bo[buffer].buflisted = true
  return buffer, warning_of(buffer)
end

local follow

local function follow_changes(file)
  vim.api.nvim_buf_attach(file.buffer, false, {
    on_lines = function(_, buffer, _, first, last, new_last)
      if files[file.path] ~= file then return true end
      local lines = vim.api.nvim_buf_get_lines(buffer, first, new_last, false)
      remember_change(file, { first = first, last = last, lines = lines })
    end,
    on_reload = function() remember_change(file, { all = true }) end,
    -- After :edit it follows the same buffer again. After the file was closed, it is loaded again for the open pages.
    on_detach = vim.schedule_wrap(function()
      if files[file.path] ~= file then return end
      files[file.path] = nil
      if next(file.pages) == nil or not vim.uv.fs_stat(file.path) then return end
      local was_closed = not vim.api.nvim_buf_is_loaded(file.buffer)
      local again = follow(file.path)
      if was_closed then vim.bo[again.buffer].buflisted = false end -- until you change it on the page
      again.pages, again.version = file.pages, file.version + 1
      send_to_pages(again, whole_text(again))
      send_unsaved()
    end),
  })
end

-- path: a real path. Returns its entry of "files".
follow = function(path)
  local file = files[path]
  if file and vim.api.nvim_buf_is_loaded(file.buffer) then return file end
  local buffer, warning = load_buffer(path)
  file = { path = path, buffer = buffer, warning = warning, pages = {}, version = 1, changes = {} }
  files[path] = file
  if not vim.bo[file.buffer].modified then vim.cmd.checktime(file.buffer) end -- loads what changed on disk
  file.on_disk = disk_state(path)
  follow_changes(file)
  return file
end

local function watch()
  local group = vim.api.nvim_create_augroup("user_markdown_page", { clear = true })
  local function on(events, run)
    vim.api.nvim_create_autocmd(events, {
      group = group,
      callback = function(event)
        for _, file in pairs(files) do
          if file.buffer == event.buf then run(file, event) end
        end
      end,
    })
  end
  -- Not after ":write other-name", which has the same buffer
  on({ "BufReadPost", "BufWritePost" }, function(file, event)
    if tree.real_path(event.match) == file.path then file.on_disk = disk_state(file.path) end
  end)
  vim.api.nvim_create_autocmd("OptionSet", {
    group = group,
    pattern = "modified",
    callback = vim.schedule_wrap(send_unsaved),
  })
  on({ "CursorMoved", "CursorMovedI", "BufEnter" }, function(file)
    if file.is_cursor_waiting or next(file.pages) == nil then return end
    file.is_cursor_waiting = true
    vim.defer_fn(function()
      file.is_cursor_waiting = false
      if vim.api.nvim_get_current_buf() ~= file.buffer then return end
      send_changes(file) -- first the text, so that the line is the right one
      send_to_pages(file, { kind = "cursor", line = vim.api.nvim_win_get_cursor(0)[1] - 1 })
    end, SEND_DELAY)
  end)
end

---------------------------------------------------------------- what the page asks for

-- An answer that the page shows as a message
local function refuse(status, message) error({ status = status, message = message }, 0) end

local function allowed_path(path)
  local real = path and path ~= "" and tree.real_path(path)
  if not real then refuse(404, "This file does not exist: " .. (path or "")) end
  for folder in pairs(folders) do
    if tree.is_inside(real, folder) then return real end
  end
  refuse(403, "This is outside the folder of the file tree: " .. path)
end

local function allowed_file(path)
  local real = allowed_path(path)
  if not tree.is_markdown(real) then refuse(403, "This is not a Markdown file: " .. path) end
  return real
end

local function in_buffer(file, run)
  local ok, reason = pcall(vim.api.nvim_buf_call, file.buffer, run)
  if not ok then refuse(409, (tostring(reason):gsub("^.*Vim%([%a]+%):", ""))) end
end

-- Sends the changes of an action of the page at once. Returns the version that it has to wait for.
local function finish(file)
  send_changes(file)
  send_unsaved()
  return { version = file.version }
end

-- The name of a copy: "name-2026-12-31.md", or "name-2026-12-31-2.md" when that exists
local function copy_path(path)
  local start, ending = path:match "^(.*)(%.[^.]*)$"
  local dated = start:gsub("%-%d%d%d%d%-%d%d%-%d%d$", ""):gsub("%-%d%d%d%d%-%d%d%-%d%d%-%d+$", "")
    .. os.date "-%Y-%m-%d"
  local copy, number = dated .. ending, 2
  while vim.uv.fs_stat(copy) do
    copy, number = ("%s-%d%s"):format(dated, number, ending), number + 1
  end
  return copy
end

local actions = {}

-- Replaces lines. "old" is what the page has there: when the file is different, nothing changes.
function actions.edit(input)
  local file = follow(allowed_file(input.file))
  if not is_chosen[file.path] then refuse(409, "First choose this file or a copy") end
  local first, last = input.first, input.first + #input.old
  if not vim.deep_equal(vim.api.nvim_buf_get_lines(file.buffer, first, last, false), input.old) then
    refuse(409, "This text changed in Neovim meanwhile")
  end
  if not vim.bo[file.buffer].modifiable then refuse(409, "This file can't be changed in Neovim") end
  vim.bo[file.buffer].buflisted = true
  in_buffer(file, function()
    vim.cmd "let &l:undolevels = &l:undolevels" -- one undo step for each edit, see :help undo-break
    vim.api.nvim_buf_set_lines(0, first, last, true, input.new)
  end)
  return finish(file)
end

function actions.save(input)
  local file = follow(allowed_file(input.file))
  local on_disk = disk_state(file.path)
  if on_disk and on_disk ~= file.on_disk then
    refuse(
      409,
      "Not saved: the file on disk was changed by another program. In Neovim, :w! keeps your text and :e! takes the "
        .. "text from disk."
    )
  end
  in_buffer(file, function() vim.cmd "silent write" end)
  return finish(file)
end

function actions.undo(input)
  local file = follow(allowed_file(input.file))
  in_buffer(file, function() vim.cmd(input.is_redo and "silent redo" or "silent undo") end)
  return finish(file)
end

-- Your answer at the first edit. A copy also gets the unsaved changes.
function actions.choose(input)
  local file = follow(allowed_file(input.file))
  if not input.is_copy then
    is_chosen[file.path] = true
    return { file = file.path }
  end
  local copy = copy_path(file.path)
  in_buffer(file, function() vim.cmd("silent keepalt write " .. vim.fn.fnameescape(copy)) end)
  copy = assert(tree.real_path(copy))
  is_chosen[copy] = true
  notify("Made the copy " .. vim.fn.fnamemodify(copy, ":~:."))
  return { file = copy }
end

-- What a page needs to start
local function describe(path)
  local file = follow(allowed_file(path))
  local warning = file.warning
  file.warning = nil
  return { file = file.path, copy_name = vim.fs.basename(copy_path(file.path)), warning = warning }
end

local function read_file(path)
  local handle = io.open(path, "rb")
  if not handle then refuse(404, "Not found") end
  local content = handle:read "*a"
  handle:close()
  return content
end

-- brogrammer_colors.lua as variables for the page: "red" is "--theme-red", and "ui.dim_text" is "--theme-ui-dim-text"
local function theme_colors()
  local lines = {}
  local function add(colors, start)
    for name, color in vim.spairs(colors) do
      if type(color) == "table" then
        add(color, start .. name .. "-")
      elseif type(color) == "string" then
        table.insert(lines, ("  %s%s: %s;"):format(start, name:gsub("_", "-"), color))
      end
    end
  end
  add(require "user.brogrammer_colors", "--theme-")
  return ":root {\n" .. table.concat(lines, "\n") .. "\n}\n"
end

local function send_asset(name, connection)
  local content_type = ASSET_TYPES[ending_of(name)]
  if not content_type or name:find("..", 1, true) or name:find "[\\:]" then refuse(404, "Not found") end
  local is_library = name:find "^libraries/"
  local cache = { is_library and "Cache-Control: max-age=86400" or "Cache-Control: no-store" }
  connection.send(200, content_type, read_file(page_folder .. "/" .. name), cache)
end

local function start_updates(path, connection)
  local file = follow(allowed_file(path))
  local send
  send = connection.stream(function()
    for _, other in pairs(files) do
      other.pages[send] = nil
    end
  end)
  send_changes(file) -- to the other pages. This one gets the whole text.
  file.pages[send] = true
  send(whole_text(file))
  last_unsaved = nil
  send_unsaved()
end

local function answer(request, connection)
  local path, query = request.path, request.query
  local function send_json(value) connection.send(200, "application/json", vim.json.encode(value)) end
  local shortcut = path:match "^open/(%d+)$"

  if request.method == "POST" then
    if not actions[path] then refuse(404, "Not found") end
    return send_json(actions[path](vim.json.decode(request.body)))
  elseif shortcut then
    local target = shortcuts[tonumber(shortcut)]
    if not target then refuse(404, "Not found") end
    return connection.send(302, "text/plain", "", { "Location: " .. target, "Cache-Control: no-store" })
  elseif path == "page" then
    return send_asset("page.html", connection)
  elseif path == "assets/theme-colors.css" then
    return connection.send(200, ASSET_TYPES.css, theme_colors())
  elseif path:find "^assets/" then
    return send_asset(path:sub(#"assets/" + 1), connection)
  elseif path == "describe" then
    return send_json(describe(query.file))
  elseif path == "updates" then
    return start_updates(query.file, connection)
  elseif path == "folder" then
    return send_json { entries = tree.list(allowed_path(query.path)) }
  elseif path == "picture" then
    local picture = allowed_path(query.file)
    local content_type = PICTURE_TYPES[ending_of(picture)]
    if not content_type then refuse(403, "This is not a picture") end
    return connection.send(200, content_type, read_file(picture))
  end
  refuse(404, "Not found")
end

local function safe_answer(request, connection)
  local ok, reason = pcall(answer, request, connection)
  if ok then return end
  local problem = type(reason) == "table" and reason or { status = 500, message = tostring(reason) }
  connection.send(problem.status, "text/plain; charset=utf-8", problem.message)
end

---------------------------------------------------------------- open

-- WSL opens the browser of Windows
function M.open_browser(url)
  local is_wsl = vim.fn.has "wsl" == 1
  if vim.fn.has "win32" == 1 or is_wsl and vim.fn.executable "cmd.exe" == 1 then
    -- cmd.exe complains about a Linux folder
    local folder = is_wsl and vim.uv.fs_stat "/mnt/c" and "/mnt/c" or nil
    local ok = pcall(vim.system, { "cmd.exe", "/c", "start", url }, { detach = true, cwd = folder })
    return ok
  end
  return vim.ui.open(url) ~= nil
end

function M.open()
  local name = vim.api.nvim_buf_get_name(0)
  local path = name ~= "" and tree.real_path(name)
  if not path then return notify("Save the file first, so that it has a name", vim.log.levels.WARN) end
  if not tree.is_markdown(path) then return notify("This is not a Markdown file (.md)", vim.log.levels.WARN) end
  if not vim.uv.fs_stat(page_folder .. "/libraries/markdown-it/markdown-it.min.js") then
    return notify("Libraries are missing. Run " .. page_folder .. "/libraries/download.sh", vim.log.levels.ERROR)
  end
  if not address then
    local port, word = require("user.web_server").start(safe_answer)
    -- Windows reaches WSL only by this name
    address = ("http://%s:%d/%s"):format(vim.fn.has "wsl" == 1 and "localhost" or "127.0.0.1", port, word)
    watch()
  end
  local folder = tree.folder_for(path)
  folders[folder] = true
  follow(path)
  -- A short address without "&" and "%", which have a meaning for cmd.exe
  local encode = function(text) return vim.uri_encode(text, "rfc3986") end
  table.insert(shortcuts, ("%s/page?folder=%s&file=%s"):format(address, encode(folder), encode(path)))
  local url = ("%s/open/%d"):format(address, #shortcuts)
  notify((M.open_browser(url) and "Opened " or "No browser found. Open this address: ") .. url)
end

return M
