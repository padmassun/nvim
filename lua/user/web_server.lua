-- A small web server inside Neovim, for the Markdown page (markdown_page.lua). Only programs on this computer can reach
-- it, and only with the random word in its address, so that a website in the same browser can't.

local M = {}

local MAX_REQUEST = 32 * 1024 * 1024
local STATUS = {
  [200] = "OK",
  [302] = "Found",
  [400] = "Bad Request",
  [403] = "Forbidden",
  [404] = "Not Found",
  [409] = "Conflict",
  [500] = "Internal Server Error",
}

-- On every answer. No scripts except the files of the page itself, so none from a Markdown file, and nothing from the
-- internet. Links don't tell a website the address of the page.
local HEADERS = {
  "Content-Security-Policy: default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; "
    .. "img-src 'self' data:; font-src 'self' data:; connect-src 'self'; base-uri 'none'; form-action 'none'; "
    .. "frame-ancestors 'none'",
  "Referrer-Policy: no-referrer",
  "X-Content-Type-Options: nosniff",
  "Connection: close",
}

local function decode(text) return (vim.uri_decode((text:gsub("+", " ")))) end

-- "GET /word/folder?path=a%20b HTTP/1.1" and the lines below it
local function parse_head(head)
  local method, target = head:match "^(%u+) (%S+) HTTP/1%.%d"
  if not method then return nil end
  local path, query_text = target:match "^([^?]*)%??(.*)$"
  local request = { method = method, path = decode(path), query = {}, headers = {} }
  for name, value in query_text:gmatch "([^&=]+)=([^&]*)" do
    request.query[decode(name)] = decode(value)
  end
  for name, value in head:gmatch "\r\n([^:\r\n]+):[ \t]*([^\r\n]*)" do
    request.headers[name:lower()] = value
  end
  return request
end

local function head_of(status, content_type, headers)
  local lines = { ("HTTP/1.1 %d %s"):format(status, STATUS[status]), "Content-Type: " .. content_type }
  vim.list_extend(lines, HEADERS)
  vim.list_extend(lines, headers or { "Cache-Control: no-store" })
  return table.concat(lines, "\r\n") .. "\r\n"
end

local function close(socket)
  if not socket:is_closing() then socket:close() end
end

-- The functions that answer a request
local function connection_of(socket)
  local connection = {}

  function connection.send(status, content_type, body, headers)
    if socket:is_closing() then return end
    local head = head_of(status, content_type, headers) .. "Content-Length: " .. #body .. "\r\n\r\n"
    socket:write({ head, body }, function() close(socket) end)
  end

  -- An answer that stays open (Server-Sent Events). Returns a function that sends a table to the page.
  function connection.stream(on_close)
    connection.on_close = on_close
    if socket:is_closing() then
      on_close()
    else
      socket:write(head_of(200, "text/event-stream") .. "\r\n")
    end
    return function(message)
      if not socket:is_closing() then socket:write("data: " .. vim.json.encode(message) .. "\n\n") end
    end
  end

  return connection
end

-- answer(request, connection) runs for each request with the right word. request.path is without that word.
-- Returns the port and the word.
function M.start(answer)
  local word = vim.text.hexencode(assert(vim.uv.random(16)))
  local server = assert(vim.uv.new_tcp())
  assert(server:bind("127.0.0.1", 0)) -- 0: a free port
  local port = server:getsockname().port
  local hosts = { ["localhost:" .. port] = true, ["127.0.0.1:" .. port] = true }

  local function handle(request, connection)
    local first, rest = request.path:match "^/([^/]*)/(.*)$"
    if first ~= word or not hosts[request.headers.host] then
      return connection.send(403, "text/plain", "Not allowed")
    end
    request.path = rest
    local ok, reason = pcall(answer, request, connection)
    if not ok then connection.send(500, "text/plain; charset=utf-8", tostring(reason)) end
  end

  local function on_connection(problem)
    if problem then return end
    local socket = assert(vim.uv.new_tcp())
    server:accept(socket)
    local connection = connection_of(socket)
    local parts, size, request, body_start, body_size = {}, 0, nil, nil, nil
    local is_done = false

    socket:read_start(function(read_problem, data)
      if read_problem or not data then -- the browser closed it
        close(socket)
        if connection.on_close then vim.schedule(connection.on_close) end
        return
      end
      if is_done then return end
      table.insert(parts, data)
      size = size + #data
      if not request then
        parts = { table.concat(parts) }
        local _, head_end = parts[1]:find("\r\n\r\n", 1, true)
        if not head_end and size < 65536 then return end
        request = head_end and parse_head(parts[1]:sub(1, head_end))
        body_start = (head_end or 0) + 1
        body_size = request and tonumber(request.headers["content-length"] or 0)
        if not body_size or body_size > MAX_REQUEST then
          is_done = true
          return connection.send(400, "text/plain", "Not a valid request")
        end
      end
      if size - body_start + 1 < body_size then return end
      is_done = true
      request.body = table.concat(parts):sub(body_start, body_start + body_size - 1)
      vim.schedule(function() handle(request, connection) end)
    end)
  end

  assert(server:listen(128, on_connection))
  return port, word
end

return M
