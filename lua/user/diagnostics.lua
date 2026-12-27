-- How errors and warnings look, and when: they and the type hints of language servers are hidden while you type.

local M = {}

local severity = vim.diagnostic.severity
-- The same icons as in the status line
local icons = {
  [severity.ERROR] = { "󰅚", "DiagnosticError" },
  [severity.WARN] = { "󰀪", "DiagnosticWarn" },
  [severity.INFO] = { "󰋽", "DiagnosticInfo" },
  [severity.HINT] = { "󰌶", "DiagnosticHint" },
}

local is_typing = false
local wants_errors, wants_hints = true, true -- the switches <Leader>ud and <Leader>uh
local worst_by_line = {} -- for each buffer: the most severe error of each line

local function find_worst(buffer)
  local worst = {}
  for _, diagnostic in ipairs(vim.diagnostic.get(buffer)) do
    local line = diagnostic.lnum + 1
    worst[line] = math.min(worst[line] or severity.HINT, diagnostic.severity)
  end
  return worst
end

-- The first column of 'statuscolumn' (options.lua). Not a sign, because it would hide the Git stripe in its column.
function M.icon()
  if not vim.wo.number and not vim.wo.relativenumber then return "" end
  if is_typing or not wants_errors or vim.v.virtnum ~= 0 then return " " end
  local worst = worst_by_line[vim.api.nvim_get_current_buf()]
  local icon = worst and icons[worst[vim.v.lnum]]
  return icon and ("%%#%s#%s%%*"):format(icon[2], icon[1]) or " "
end

local function update()
  vim.diagnostic.enable(wants_errors and not is_typing)
  vim.lsp.inlay_hint.enable(wants_hints and not is_typing)
end

local function set_typing(value)
  if value == is_typing then return end
  is_typing = value
  update()
end

function M.has_errors() return wants_errors end

function M.set_errors(value)
  wants_errors = value
  update()
end

function M.has_hints() return wants_hints end

function M.set_hints(value)
  wants_hints = value
  update()
end

function M.setup()
  vim.diagnostic.config {
    virtual_text = { prefix = "■" },
    underline = true,
    signs = false,
    severity_sort = true,
    float = { source = true },
  }
  vim.lsp.inlay_hint.enable(true)
  for _, buffer in ipairs(vim.api.nvim_list_bufs()) do -- only has some after :Reload
    worst_by_line[buffer] = find_worst(buffer)
  end

  local group = vim.api.nvim_create_augroup("user_diagnostics", { clear = true })
  vim.api.nvim_create_autocmd("DiagnosticChanged", {
    group = group,
    callback = function(event) worst_by_line[event.buf] = find_worst(event.buf) end,
  })
  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    callback = function(event) worst_by_line[event.buf] = nil end,
  })
  -- Not InsertLeave, which does not run for Ctrl+C
  vim.api.nvim_create_autocmd("ModeChanged", {
    group = group,
    callback = function()
      local mode = vim.v.event.new_mode
      -- A command, also one that a key runs from insert mode, such as Ctrl+S, changes nothing
      if mode:find "^[ct]" or mode:find "^no" then return end
      -- Insert, replace, one normal command from there (Ctrl+O), and the fields of a function call
      set_typing(mode:find "^[iRsS\19]" ~= nil or mode:find "^ni" ~= nil)
    end,
  })
end

return M
