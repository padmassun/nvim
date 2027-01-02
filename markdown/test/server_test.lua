-- nvim --clean --headless -l markdown/test/server_test.lua
-- Tests lua/user/markdown_page.lua as the browser uses it, in a new temporary folder. Also for Windows.

local config = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))))
vim.opt.rtp:prepend(config)
vim.o.hidden = true
local is_windows = vim.fn.has "win32" == 1

local page = require "user.markdown_page"
local tree = require "user.markdown_tree"
local failures, count = 0, 0

local function check(name, is_right, details)
  count = count + 1
  if is_right then return end
  failures = failures + 1
  print("FAILED: " .. name .. (details and "\n  " .. vim.inspect(details) or ""))
end

local function same(name, value, expected)
  check(name, vim.deep_equal(value, expected), { got = value, expected = expected })
end

---------------------------------------------------------------- files

local base = vim.fs.normalize(vim.fn.tempname())
local folder = base .. "/pro ject"
vim.fn.mkdir(base .. "/swap", "p")
vim.o.directory = base .. "/swap//"
vim.o.updatecount = 200 -- "nvim -l" has no swap files
vim.fn.mkdir(folder .. "/sub/deeper", "p")
vim.fn.mkdir(folder .. "/.hidden", "p")
vim.fn.mkdir(folder .. "/node_modules", "p")

local function write(path, text)
  local handle = assert(io.open(path, "wb"))
  handle:write(text)
  handle:close()
end

local function read(path)
  local handle = assert(io.open(path, "rb"))
  local text = handle:read "*a"
  handle:close()
  return text
end

local first_text = "# Title\n\n| a | b |\n|---|---|\n| 1 |  |\n"
write(folder .. "/first.md", first_text)
write(folder .. "/sub/50% – two.md", "text\r\nmore\r\n")
write(folder .. "/notes.txt", "secret")
write(folder .. "/picture.png", "\137PNG\r\n\26\n\0\1")
write(base .. "/outside.md", "outside")
vim.uv.fs_symlink(base .. "/outside.md", folder .. "/link.md") -- Windows may not allow it
folder = tree.real_path(folder)
local first = folder .. "/first.md"
local second = folder .. "/sub/50% – two.md"

---------------------------------------------------------------- a browser

local url
page.open_browser = function(opened)
  url = opened
  return true
end
local notify = vim.notify
vim.notify = function() end

vim.cmd.cd(vim.fn.fnameescape(folder))
vim.cmd.edit(vim.fn.fnameescape(first))
page.open()
local port, word = url:match "^http://[^:]+:(%d+)/(%x+)/open/1$"
check("a short address", port ~= nil, url)

-- parts: the request is sent in pieces, with a pause
local function raw_request(text, options)
  options = options or {}
  local socket, answer, is_closed = vim.uv.new_tcp(), {}, false
  socket:connect("127.0.0.1", tonumber(port), function()
    socket:read_start(function(_, data)
      if data then
        table.insert(answer, data)
      else
        is_closed = true
      end
    end)
    if options.parts then
      local position = 1
      local timer = vim.uv.new_timer()
      timer:start(0, 1, function()
        socket:write(text:sub(position, position + options.parts - 1))
        position = position + options.parts
        if position > #text then timer:close() end
      end)
    else
      socket:write(text)
    end
  end)
  if options.stream then
    return function() return table.concat(answer) end, function() socket:close() end
  end
  vim.wait(20000, function() return is_closed end, 5)
  socket:close()
  local whole = table.concat(answer)
  local head, body = whole:match "^(.-)\r\n\r\n(.*)$"
  return tonumber((head or ""):match "^HTTP/1.1 (%d+)"), body, head
end

local function encode(text) return vim.uri_encode(text, "rfc3986") end

local function get(path, options)
  options = options or {}
  local target = ("/%s/%s"):format(options.word or word, path)
  return raw_request(
    ("GET %s HTTP/1.1\r\nHost: %s\r\n\r\n"):format(target, options.host or "localhost:" .. port),
    options
  )
end

local function post(action, data, options)
  local body = vim.json.encode(data)
  local request = ("POST /%s/%s HTTP/1.1\r\nHost: localhost:%s\r\nContent-Length: %d\r\n\r\n%s"):format(
    word,
    action,
    port,
    #body,
    body
  )
  local status, answer = raw_request(request, options)
  local ok, decoded = pcall(vim.json.decode, answer)
  return status, ok and decoded or answer
end

---------------------------------------------------------------- who may ask, and for what

local status, body, head = get "open/1"
same("the short address leads to the page", status, 302)
local location = head:match "Location: ([^\r]*)"
check(
  "the page has the folder and file",
  location:find("folder=" .. encode(folder) .. "&file=" .. encode(first), 1, true),
  location
)

same("wrong word", get("page", { word = "0000" }), 403)
same("wrong host", get("page", { host = "evil.example:" .. port }), 403)
same("wrong port", get("page", { host = "localhost:1" }), 403)
same("not HTTP", raw_request "hello\r\n\r\n", 400)
same("too large", raw_request "POST /x/edit HTTP/1.1\r\nContent-Length: 99999999999\r\n\r\n", 400)

status, body, head = get "page"
same("the page", status, 200)
check("the page has its content", body:find 'id="page%-text"' ~= nil)
check("no scripts from the text", head:find("script-src 'self';", 1, true) ~= nil)
same("an asset", get "assets/page.js", 200)
status, body = get "assets/theme-colors.css"
check(
  "the colors of the theme",
  body:find("--theme-red: " .. require("user.brogrammer_colors").red .. ";", 1, true),
  body
)
same("a font", get "assets/libraries/katex/fonts/KaTeX_Main-Regular.woff2", 200)
same("no asset outside", get "assets/../lua/user/markdown_page.lua", 404)
same("no asset outside, encoded", get "assets/%2e%2e/init.lua", 404)
same("no asset outside, Windows", get "assets/..%5c..%5cpage.js", 404)
same("no script file", get "assets/libraries/download.sh", 404)

same("a picture", get("picture?file=" .. encode(folder .. "/picture.png")), 200)
status, body = get("picture?file=" .. encode(folder .. "/picture.png"))
same("a picture is unchanged", body, "\137PNG\r\n\26\n\0\1")
same("no other files", get("picture?file=" .. encode(folder .. "/notes.txt")), 403)
same("no other files to edit", get("describe?file=" .. encode(folder .. "/notes.txt")), 403)
same("nothing outside", get("describe?file=" .. encode(base .. "/outside.md")), 403)
same("nothing outside with ..", get("describe?file=" .. encode(folder .. "/../outside.md")), 403)
same("no folder outside", get("folder?path=" .. encode(base)), 403)
same("a missing file", get("describe?file=" .. encode(folder .. "/none.md")), 404)
if vim.uv.fs_lstat(folder .. "/link.md") then
  same("nothing outside through a link", get("describe?file=" .. encode(folder .. "/link.md")), 403)
elseif not is_windows then
  check("the link for the test exists", false)
end
if is_windows then same("another drive", get("folder?path=" .. encode "C:/Windows"), 403) end

---------------------------------------------------------------- file tree

local function names(path)
  local _, answer = get("folder?path=" .. encode(path))
  return vim.tbl_map(function(entry) return entry.name end, vim.json.decode(answer).entries)
end
local shown = vim.tbl_filter(function(name) return name ~= "link.md" end, names(folder))
same("folders first, only Markdown files, nothing hidden", shown, { "sub", "first.md" })
same("a folder in it", names(folder .. "/sub"), { "deeper", "50% – two.md" })

local has_read = {}
local read_folder = vim.fs.dir
vim.fs.dir = function(path, ...)
  table.insert(has_read, path)
  return read_folder(path, ...)
end
names(folder)
vim.fs.dir = read_folder
same("only one folder is read", has_read, { folder })

---------------------------------------------------------------- live updates

local function messages(received)
  local found = {}
  for data in received():gmatch "data: ([^\n]*)\n\n" do
    table.insert(found, vim.json.decode(data))
  end
  return found
end

local function last_message(received, kind)
  local found
  for _, message in ipairs(messages(received)) do
    if message.kind == kind then found = message end
  end
  return found
end

local received, stop = get("updates?file=" .. encode(first), { stream = true })
vim.wait(2000, function() return last_message(received, "text") ~= nil end, 5)
local text = last_message(received, "text")
same("the page gets the text", text.lines, vim.split(vim.trim(first_text), "\n"))
check("the first edit has a question", text.must_ask)

vim.api.nvim_buf_set_lines(0, 0, 1, false, { "# New θ", "" })
local started = vim.uv.hrtime()
vim.wait(2000, function() return last_message(received, "changes") ~= nil end, 1)
local delay = (vim.uv.hrtime() - started) / 1e6
local changes = last_message(received, "changes")
same("a change in Neovim", changes.changes, { { first = 0, last = 1, lines = { "# New θ", "" } } })
same("its version", changes.version, text.version + 1)
check("it comes fast", delay < 100, delay)
same("it is not saved", read(first), first_text)
vim.wait(
  500,
  function() return last_message(received, "unsaved") and #last_message(received, "unsaved").paths == 1 end,
  5
)
same("the page knows that it is not saved", last_message(received, "unsaved").paths, { first })
vim.cmd "silent undo"

---------------------------------------------------------------- edits

local row = { "| 1 |  |" }
status, body = post("edit", { file = first, first = 4, old = row, new = { "| 1 | 2 |" } })
same("no edit before the choice", { status, body }, { 409, "First choose this file or a copy" })
same("the choice", { post("choose", { file = first, is_copy = false }) }, { 200, { file = first } })

local buffer = vim.api.nvim_get_current_buf()
local function lines_of(number) return vim.api.nvim_buf_get_lines(number, 0, -1, false) end
status, body = post("edit", { file = first, first = 4, old = row, new = { "| 1 | θ |" } })
same("an edit", status, 200)
same("the edit is in Neovim", lines_of(buffer)[5], "| 1 | θ |")
same("the edit is not on disk", read(first), first_text)
changes = last_message(received, "changes")
same("the page has the version that it waits for", changes.version, body.version)

status = post("edit", { file = first, first = 4, old = { "| 1 | θ |" }, new = { "| 1 | θ |", "|  |  |" } })
same("a new row", status, 200)
vim.cmd "silent undo"
same("one undo for one edit", #lines_of(buffer), 5)
same("one undo for one edit", lines_of(buffer)[5], "| 1 | θ |")
status, body = post("undo", { file = first })
same("undo from the page", { status, lines_of(buffer)[5] }, { 200, row[1] })
post("undo", { file = first, is_redo = true })
same("redo from the page", lines_of(buffer)[5], "| 1 | θ |")

local before = lines_of(buffer)
status, body = post("edit", { file = first, first = 4, old = row, new = { "x" } })
same("an old text is refused", { status, body }, { 409, "This text changed in Neovim meanwhile" })
status = post("edit", { file = first, first = 90, old = {}, new = { "x" } })
check("a line after the end is refused", status ~= 200, status)
same("nothing changed", lines_of(buffer), before)
same("an edit outside is refused", post("edit", { file = base .. "/outside.md", first = 0, old = {}, new = {} }), 403)
same("an unknown action", post("quit", {}), 404)

vim.bo[buffer].modifiable = false
status = post("edit", { file = first, first = 4, old = { "| 1 | θ |" }, new = { "x" } })
same("a file that can't be changed", status, 409)
vim.bo[buffer].modifiable = true

---------------------------------------------------------------- save

same("save", post("save", { file = first }), 200)
same("it is on disk", read(first), (first_text:gsub("| 1 |  |", "| 1 | θ |")))
same("no unsaved files", #last_message(received, "unsaved").paths, 0)

post("edit", { file = first, first = 0, old = { "# Title" }, new = { "# Mine" } })
write(first, "changed by another program\n")
for _ = 1, 2 do
  status, body = post("save", { file = first })
  check("no save over a change on disk", status == 409 and body:find "changed by another program", { status, body })
end
same("the other text is still there", read(first), "changed by another program\n")
vim.cmd "silent edit!"
vim.wait(500, function() return last_message(received, "text").lines[1] == "changed by another program" end, 5)
same("the page follows :edit!", last_message(received, "text").lines, { "changed by another program" })
vim.api.nvim_buf_set_lines(0, 0, 1, false, { "again" })
vim.wait(500, function() return last_message(received, "changes").changes[1].lines[1] == "again" end, 5)
same("and what comes after it", last_message(received, "changes").changes[1].lines, { "again" })
same("save works again", post("save", { file = first }), 200)

---------------------------------------------------------------- another file, in the background

status, body = get("describe?file=" .. encode(second))
same("a file from the tree", status, 200)
same("Neovim stays at its file", vim.api.nvim_get_current_buf(), buffer)
local second_buffer = vim.fn.bufadd(second)
check("it is in the list of files", vim.bo[second_buffer].buflisted)
post("choose", { file = second })
same("an edit in it", post("edit", { file = second, first = 0, old = { "text" }, new = { "new" } }), 200)
same("save it", post("save", { file = second }), 200)
same("CRLF stays", read(second), "new\r\nmore\r\n")

---------------------------------------------------------------- a file that another Neovim has open

local function open_elsewhere(name, command)
  write(folder .. "/" .. name, "on disk\n")
  local swap_files = #vim.fn.glob(base .. "/swap/*", true, true)
  local other = vim.system {
    vim.v.progpath,
    "--clean",
    "--headless",
    "--cmd",
    "set directory=" .. vim.fn.fnameescape(vim.o.directory),
    "-c",
    command,
    folder .. "/" .. name,
  }
  vim.wait(5000, function() return #vim.fn.glob(base .. "/swap/*", true, true) > swap_files end, 20)
  vim.wait(500)
  return other
end
local unchanged = open_elsewhere("unchanged.md", "")
status, body = get("describe?file=" .. encode(folder .. "/unchanged.md"))
same("a file that is open elsewhere", status, 200)
same("no warning for it", vim.json.decode(body).warning, nil)
same("it has its text", lines_of(vim.fn.bufadd(folder .. "/unchanged.md")), { "on disk" })
local changed = open_elsewhere("changed.md", "call setline(1, 'elsewhere') | preserve")
status, body = get("describe?file=" .. encode(folder .. "/changed.md"))
same("a file with unsaved changes elsewhere", status, 200)
check("a warning for it", vim.json.decode(body).warning:find "another Neovim", body)
status, body = get("describe?file=" .. encode(folder .. "/changed.md"))
same("the warning comes once", vim.json.decode(body).warning, nil)
check("other messages are as before", not vim.o.shortmess:find "A")
unchanged:kill "sigkill"
changed:kill "sigkill"
write(folder .. "/crashed.md", "on disk\n")
local crashed = open_elsewhere("crashed.md", "call setline(1, 'lost') | preserve")
crashed:kill "sigkill"
crashed:wait()
status, body = get("describe?file=" .. encode(folder .. "/crashed.md"))
check("a warning after a crash", status == 200 and vim.json.decode(body).warning:find "crashed", body)

---------------------------------------------------------------- a copy

post("edit", { file = second, first = 1, old = { "more" }, new = { "unsaved" } })
status, body = post("choose", { file = second, is_copy = true })
local copy = body.file
same("the name of a copy", vim.fs.basename(copy), "50% – two" .. os.date "-%Y-%m-%d" .. ".md")
same("a copy has the unsaved text", read(copy), "new\r\nunsaved\r\n")
same("the original is unchanged", read(second), "new\r\nmore\r\n")
same("no question for the copy", post("edit", { file = copy, first = 0, old = { "new" }, new = { "copy" } }), 200)
_, body = post("choose", { file = second, is_copy = true })
same("a second copy", vim.fs.basename(body.file), "50% – two" .. os.date "-%Y-%m-%d" .. "-2.md")
_, body = post("choose", { file = body.file, is_copy = true })
same("a copy of a copy has one date", vim.fs.basename(body.file), "50% – two" .. os.date "-%Y-%m-%d" .. "-3.md")

---------------------------------------------------------------- a closed file, and large ones

vim.cmd "silent enew"
vim.api.nvim_buf_delete(buffer, { force = true })
vim.wait(500, function() return last_message(received, "text").lines[1] == "again" end, 5)
status, body = post("edit", { file = first, first = 0, old = { "again" }, new = { "after it was closed" } })
same("a file that you closed in Neovim", status, 200)
vim.wait(500, function() return #last_message(received, "changes").changes == 1 end, 5)
same("its page is up to date", last_message(received, "changes").changes[1].lines, { "after it was closed" })
stop()

local large = {}
for i = 1, 60000 do
  large[i] = ("| %d | %s |"):format(i, ("x"):rep(30))
end
status = post("edit", { file = first, first = 0, old = { "after it was closed" }, new = large }, { parts = 65536 })
same("a large edit in pieces", status, 200)
same("a large edit is complete", lines_of(vim.fn.bufadd(first)), large)

vim.notify = notify
vim.fn.delete(base, "rf")
print(("server: %d checks, %d failed"):format(count, failures))
os.exit(failures == 0 and 0 or 1)
