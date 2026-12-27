-- The panels of the box with the places of a name (code_places.lua), and the colors and text functions that the lists of
-- answer_list.lua use too. "ui" is a table of such a box. It has { window, buffer } for each of its panels, by name.

local M = {}

local marks = vim.api.nvim_create_namespace "user_panels"

-- Colors of other groups without their background, which is meant for other places
function M.set_colors()
  for name, group in pairs {
    PanelNumber = "LineNr",
    PanelCurrent = "CursorLineNr",
    PanelUnsaved = "DiagnosticWarn",
    PanelHint = "Comment",
    PanelActive = "CursorLineNr",
  } do
    local color = vim.api.nvim_get_hl(0, { name = group, link = false })
    vim.api.nvim_set_hl(0, name, { fg = color.fg, bold = color.bold })
  end
end

-- Opens a panel, or moves it when it is already open. place: { row, col, width, height }
function M.show(ui, name, place, options)
  local config = vim.tbl_extend("error", { relative = "editor", border = "single" }, place, options)
  local part = ui[name]
  if part then
    vim.api.nvim_win_set_config(part.window, config)
    return
  end
  local buffer = vim.api.nvim_create_buf(false, true)
  vim.bo[buffer].bufhidden = "wipe"
  config.style = "minimal"
  local window = vim.api.nvim_open_win(buffer, false, config)
  vim.wo[window].wrap = false
  ui[name] = { window = window, buffer = buffer }
end

-- Starts with "…" when it is too long, because the end of a path says the most. Also returns how many characters are gone.
function M.shorten(text, width)
  local length, removed = vim.fn.strchars(text), 0
  if vim.api.nvim_strwidth(text) <= width then return text, 0 end
  local rest = text
  while removed < length and vim.api.nvim_strwidth(rest) >= width do
    removed = removed + 1
    rest = vim.fn.strcharpart(text, removed)
  end
  return "…" .. rest, removed - 1
end

function M.loaded_buffer(path)
  local buffer = vim.fn.bufnr("^" .. vim.fn.escape(path, "\\*?[]{},") .. "$")
  return buffer ~= -1 and vim.api.nvim_buf_is_loaded(buffer) and buffer or nil
end

-- The lines of a file, with its unsaved changes when it is open
function M.read(path)
  local buffer = M.loaded_buffer(path)
  if buffer then return vim.api.nvim_buf_get_lines(buffer, 0, -1, false) end
  if vim.fn.filereadable(path) == 0 then return {} end
  return vim.tbl_map(function(line) return (line:gsub("\r$", "")) end, vim.fn.readfile(path))
end

-- Only the colors: setting 'filetype' would also start a language server
function M.color_code(buffer, filetype)
  vim.treesitter.stop(buffer)
  vim.bo[buffer].syntax = ""
  if not filetype or filetype == "" then return end
  local language = vim.treesitter.language.get_lang(filetype) or filetype
  if not pcall(vim.treesitter.start, buffer, language) then vim.bo[buffer].syntax = filetype end
end

-- highlights: { line, first byte, last byte, group }, counted from 0. With a last byte of -1, the color fills the line.
function M.set_lines(buffer, lines, highlights)
  vim.bo[buffer].modifiable = true
  vim.api.nvim_buf_set_lines(buffer, 0, -1, false, lines)
  vim.bo[buffer].modifiable = false
  vim.api.nvim_buf_clear_namespace(buffer, marks, 0, -1)
  for _, highlight in ipairs(highlights) do
    local line, first, last, group = unpack(highlight)
    local options = { end_col = last, hl_group = group }
    if last == -1 then
      -- Not with line_hl_group: that would cover the colors of the words
      options = { end_row = line + 1, hl_group = group, hl_eol = true, priority = 90 }
    end
    vim.api.nvim_buf_set_extmark(buffer, marks, line, first, options)
  end
end

-- keys: { keys, what they do, function, names for the help }
function M.set_keys(buffer, mode, keys)
  for _, key in ipairs(keys) do
    for _, lhs in ipairs(key[1]) do
      -- Not at once for the keys after Space, which are longer
      local options = { buffer = buffer, nowait = not lhs:find "^<Leader>", desc = key[2] }
      vim.keymap.set(mode, lhs, key[3], options)
    end
  end
end

-- The help window (?), over the others. sections: { title, keys as above }. When what a key does starts with
-- the letter of the key, that letter is marked too: a Accept.
-- The colors are those of the key popup, which-key.
function M.show_keys(ui, sections, when_hidden)
  local lines, highlights = {}, {}
  for _, section in ipairs(sections) do
    table.insert(lines, " " .. section[1])
    table.insert(highlights, { #lines - 1, 0, #lines[#lines], "WhichKeyGroup" })
    for _, key in ipairs(section[2]) do
      local name = key[4] or key[1][1]
      table.insert(lines, "  " .. name .. (" "):rep(14 - vim.api.nvim_strwidth(name)) .. key[2])
      table.insert(highlights, { #lines - 1, 0, 2 + #name, key.highlight or "WhichKey" })
      local letter = name:match "^%a%f[%A]"
      if letter and letter:lower() == key[2]:sub(1, 1):lower() then
        local start = #lines[#lines] - #key[2]
        table.insert(highlights, { #lines - 1, start, start + 1, "WhichKey" })
      end
    end
  end

  local width, height = math.min(52, vim.o.columns - 2), math.min(#lines, vim.o.lines - 4)
  M.show(ui, "help", {
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.max(0, math.floor((vim.o.columns - width) / 2) - 1),
    width = width,
    height = height,
  }, { title = " Keys ", zindex = 60 }) -- above the other windows
  local window, buffer = ui.help.window, ui.help.buffer
  M.set_lines(buffer, lines, highlights)
  vim.api.nvim_set_current_win(window)

  local function hide()
    ui.help = nil
    when_hidden()
    vim.api.nvim_win_close(window, true)
  end
  M.set_keys(buffer, "n", { { { "?", "q", "<Esc>" }, "Back", hide } })
end

return M
