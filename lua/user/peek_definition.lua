-- Shows the whole code of the function or class under the cursor in the popup that K uses, without going to its file.
-- As with K: it closes when the cursor moves, the same key again goes into it to scroll, and q closes it there.

local panels = require "user.panels"

local M = {}

local METHOD = "textDocument/definition"
local LINES_WITHOUT_PARSER = 30

local function notify(message) vim.notify(message, vim.log.levels.INFO, { title = "Language server" }) end

-- The first and last line of the definition whose name is at this line and column, all counted from 0.
-- Tree-sitter knows where a function ends. The language server often gives only the place of its name.
local function find_lines(lines, filetype, line, column)
  local language = vim.treesitter.language.get_lang(filetype) or filetype
  local text = table.concat(lines, "\n")
  local has_parser, parser = pcall(vim.treesitter.get_string_parser, text, language)
  if not has_parser or not parser then return line, math.min(line + LINES_WITHOUT_PARSER, #lines) - 1 end
  local node = parser:parse()[1]:root():named_descendant_for_range(line, column, line, column)
  local first, last = line, line
  -- Up to the largest part of the code that starts on this line, but not to the block or file around it
  while node and node:parent() and not node:type():find "block" do
    local from, _, to, to_column = node:range()
    if to_column == 0 then to = to - 1 end
    if from == line then
      last = math.max(last, to)
    elseif node:type() == "decorated_definition" then
      first = from
    end
    if from < line then break end
    node = node:parent()
  end
  return first, last
end

-- The code of one place as Markdown, so that it gets its colors
local function code_of(location, encoding)
  local path = vim.uri_to_fname(location.targetUri or location.uri)
  local start = (location.targetSelectionRange or location.range).start
  local lines = panels.read(path)
  local line_text = lines[start.line + 1]
  if not line_text then return nil end
  local filetype = vim.filetype.match { filename = path, contents = lines } or ""
  local column = vim.str_byteindex(line_text, encoding, start.character, false)
  local first, last = find_lines(lines, filetype, start.line, column)
  local code = vim.text.indent(0, table.concat(vim.list_slice(lines, first + 1, last + 1), "\n"))
  local fence = code:find "```" and "``````" or "```"
  return fence .. filetype .. "\n" .. code .. "\n" .. fence
end

function M.show()
  local window, buffer = vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(window)
  local function params(client) return vim.lsp.util.make_position_params(window, client.offset_encoding) end
  vim.lsp.buf_request_all(buffer, METHOD, params, function(results)
    -- Not when you went on in the meantime
    if vim.api.nvim_get_current_win() ~= window or vim.api.nvim_get_current_buf() ~= buffer then return end
    if not vim.deep_equal(vim.api.nvim_win_get_cursor(window), cursor) or vim.fn.mode() ~= "n" then return end
    local codes = {}
    for client_id, answer in pairs(results) do
      local client, result = vim.lsp.get_client_by_id(client_id), answer.result or {}
      for _, location in ipairs(vim.islist(result) and result or { result }) do
        local code = client and code_of(location, client.offset_encoding)
        if code and not vim.list_contains(codes, code) then table.insert(codes, code) end
      end
    end
    if #codes == 0 then return notify("Found no definition of " .. vim.fn.expand "<cword>") end
    local contents = vim.split(table.concat(codes, "\n---\n"), "\n")
    vim.lsp.util.open_floating_preview(contents, "markdown", { focus_id = METHOD })
  end)
end

return M
