-- Renames the name under the cursor in all files, with the language server. Shows the places first
-- (change_preview.lua).

local panels = require "user.panels"

local M = {}

local METHOD, PREPARE = "textDocument/rename", "textDocument/prepareRename"

local function warn(message) vim.notify(message, vim.log.levels.WARN, { title = "Rename" }) end

-- Differs after any change, in Neovim or on disk
local function stamp_of(path)
  local buffer, stat = panels.loaded_buffer(path), vim.uv.fs_stat(path)
  local on_disk = stat and { stat.mtime.sec, stat.mtime.nsec, stat.size } or {}
  return vim.inspect { buffer and vim.api.nvim_buf_get_changedtick(buffer) or false, on_disk }
end

local descriptions = { rename = "Rename the file to %s", create = "Create the file %s", delete = "Delete the file %s" }

-- The files of the server's answer, as change_preview.lua wants them. Each place also has its "edit" from the answer.
local function find_files(document_changes, encoding)
  local files, by_path = {}, {}
  local function file_of(uri)
    local path = vim.fs.normalize(vim.uri_to_fname(uri))
    if not by_path[path] then
      by_path[path] = { path = path, lines = panels.read(path), places = {}, stamp = stamp_of(path) }
      table.insert(files, by_path[path])
    end
    return by_path[path]
  end
  for _, change in ipairs(document_changes) do
    if change.kind then
      local new_name = vim.fn.fnamemodify(vim.uri_to_fname(change.newUri or change.uri), ":~:.")
      local place = { description = descriptions[change.kind]:format(new_name), edit = change }
      table.insert(file_of(change.oldUri or change.uri).places, place)
    else
      local file = file_of(change.textDocument.uri)
      local function position(from_server)
        local line = file.lines[from_server.line + 1] or ""
        return { from_server.line, vim.str_byteindex(line, encoding, from_server.character, false) }
      end
      for _, edit in ipairs(change.edits) do
        table.insert(file.places, {
          first = position(edit.range.start),
          last = position(edit.range["end"]),
          text = edit.newText,
          edit = edit,
        })
      end
    end
  end
  files = vim.tbl_filter(function(file) return #file.places > 0 end, files)
  for _, file in ipairs(files) do
    table.sort(file.places, function(a, b)
      if not a.first or not b.first then return b.first ~= nil and a.first == nil end
      if a.first[1] ~= b.first[1] then return a.first[1] < b.first[1] end
      return a.first[2] < b.first[2]
    end)
  end
  table.sort(files, function(a, b) return a.path < b.path end)
  return files
end

local function apply(document_changes, files, accepted, encoding)
  for _, file in ipairs(files) do
    if stamp_of(file.path) ~= file.stamp then
      warn(vim.fn.fnamemodify(file.path, ":~:.") .. " has changed in the meantime. Nothing was renamed, try again.")
      return
    end
  end
  local is_accepted, place_count, file_count = {}, 0, 0
  for _, file in ipairs(files) do
    local count = 0
    for _, place in ipairs(file.places) do
      if accepted[place] then
        is_accepted[place.edit] = true
        count = count + 1
      end
    end
    place_count = place_count + count
    if count > 0 then file_count = file_count + 1 end
  end

  local changes = {}
  for _, change in ipairs(document_changes) do
    if change.kind then
      if is_accepted[change] then table.insert(changes, change) end
    else
      local edits = vim.tbl_filter(function(edit) return is_accepted[edit] end, change.edits)
      for _, edit in ipairs(edits) do
        edit.annotationId = nil -- Neovim would ask again about these
      end
      -- Without the version, because the stamps above are checked instead
      local document = { uri = change.textDocument.uri, version = vim.NIL }
      if #edits > 0 then table.insert(changes, { textDocument = document, edits = edits }) end
    end
  end
  vim.lsp.util.apply_workspace_edit({ documentChanges = changes }, encoding)
  local function count(number, name) return ("%d %s%s"):format(number, name, number == 1 and "" or "s") end
  vim.notify(
    ("Renamed %s in %s. :wa saves all."):format(count(place_count, "place"), count(file_count, "file")),
    vim.log.levels.INFO,
    { title = "Rename" }
  )
end

local function request(client, buffer, params, old_name)
  client:request(METHOD, params, function(problem, result)
    if problem then return warn(problem.message or "The language server cannot rename this") end
    local document_changes = result and result.documentChanges
    if result and not document_changes then
      document_changes = {}
      for uri, edits in pairs(result.changes or {}) do
        table.insert(document_changes, { textDocument = { uri = uri }, edits = edits })
      end
    end
    local files = find_files(document_changes or {}, client.offset_encoding)
    if #files == 0 then return warn "The language server found nothing to rename" end
    require("user.change_preview").open {
      title = ("Rename %s to %s"):format(old_name, params.newName),
      files = files,
      apply = function(accepted) apply(document_changes, files, accepted, client.offset_encoding) end,
    }
  end, buffer)
end

local function ask(client, buffer, params, old_name)
  require("snacks").input({
    prompt = "Rename " .. old_name .. " to",
    default = old_name,
    win = { relative = "cursor", row = 1, col = 0, width = math.max(30, #old_name + 20) },
  }, function(new_name)
    if not new_name or new_name == "" or new_name == old_name then return end
    params.newName = new_name
    request(client, buffer, params, old_name)
  end)
end

function M.start()
  local buffer, window = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
  local client = vim.lsp.get_clients({ bufnr = buffer, method = METHOD })[1]
  if not client then return warn "No language server can rename here" end
  local params = vim.lsp.util.make_position_params(window, client.offset_encoding)
  local word = vim.fn.expand "<cword>"
  if not client:supports_method(PREPARE, buffer) then return ask(client, buffer, params, word) end

  client:request(PREPARE, params, function(problem, result)
    if problem or not result then return warn "There is nothing to rename here" end
    local name = result.placeholder
    local range = result.range or (result.start and result)
    if not name and range then
      local text = vim.api.nvim_buf_get_lines(buffer, range.start.line, range.start.line + 1, false)[1] or ""
      local first = vim.str_byteindex(text, client.offset_encoding, range.start.character, false)
      local last = vim.str_byteindex(text, client.offset_encoding, range["end"].character, false)
      name = text:sub(first + 1, last)
    end
    ask(client, buffer, params, name or word)
  end, buffer)
end

return M
