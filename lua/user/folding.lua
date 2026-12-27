-- Fold helpers for nvim-ufo (used from lua/plugins/folding.lua).
--
-- Two features live here:
--
-- 1. A fold provider (M.get_folds) that starts from ufo's stock treesitter folds and, for
--    Python only, reshapes the folds of `def` / `class` statements whose header spans several
--    lines. Stock treesitter gives such a function ONE fold starting on the `def` line, plus a
--    separate "parameters" fold also starting on the `def` line. Both chevrons therefore sit on
--    the same line, and `zc` there only ever closes the parameter list, never the body.
--    We instead produce two folds, like VS Code:
--
--        def long_name(          <- fold A starts here  (header: this line .. line before `):`)
--            self,                  A ends one line before the line holding the colon
--            other,
--        ):                      <- fold B starts here  (body: the `):` line .. end of function)
--            """Docstring."""       B includes the docstring and everything below it
--            return 1
--
--    Single-line headers (`def f(x):`) are untouched: the stock whole-function fold is already
--    correct because the colon is on the `def` line.
--
-- 2. M.close_level(n): "fold only the regions at nesting level n", like VS Code's
--    Ctrl+K Ctrl+N. Parents and children of that level are left exactly as they are.

local M = {}

local foldingrange = require "ufo.model.foldingrange"

-- Matches every function and class definition node; the capture is the whole definition.
local PYTHON_HEADER_QUERY = "[(function_definition) (class_definition)] @definition"

-- Treesitter node ranges are end-exclusive: a node that ends right after a newline reports an
-- end position of (next_row, column 0). Step back one row so the fold ends on the last row that
-- really contains code (0-based, inclusive).
local function last_row_of(node)
  local start_row, _, end_row, end_column = node:range()
  if end_column == 0 and end_row > start_row then end_row = end_row - 1 end
  return end_row
end

-- Returns the 0-based row of the `:` that ends the header of a def/class node, i.e. the row of
-- the `):` line for a multi-line header. Returns nil if no colon child is found.
local function header_colon_row(definition_node)
  for child in definition_node:iter_children() do
    if child:type() == ":" then return (child:range()) end
  end
  return nil
end

-- True for the stock folds that must be dropped because we replace them with the header/body
-- pair. Both candidates start on the `def` line:
--   * the whole-definition fold (its kind is the node type, e.g. "function_definition")
--   * the parameters fold (ends at or before the colon row)
-- Folds of the same start line that are neither (e.g. nothing else today) are kept.
local function is_replaced_by_header_folds(range, definition_row, colon_row, definition_type)
  return range.startLine == definition_row and (range.kind == definition_type or range.endLine <= colon_row)
end

-- For every multi-line def/class header in the buffer: remove the stock folds described above
-- and add fold A (header) and fold B (body). Rows are 0-based and inclusive, as ufo expects.
local function split_multiline_python_headers(bufnr, ranges)
  local parser = vim.treesitter.get_parser(bufnr, "python")
  local query = vim.treesitter.query.parse("python", PYTHON_HEADER_QUERY)
  local root = parser:parse()[1]:root()

  for _, definition_node in query:iter_captures(root, bufnr) do
    local definition_row = definition_node:range()
    local colon_row = header_colon_row(definition_node)
    -- Only headers that span several lines are reshaped (the colon is below the `def` line)
    if colon_row and colon_row > definition_row then
      local definition_type = definition_node:type()
      ranges = vim.tbl_filter(
        function(range) return not is_replaced_by_header_folds(range, definition_row, colon_row, definition_type) end,
        ranges
      )
      local last_row = last_row_of(definition_node)
      -- Fold A: header lines only. Needs 2+ lines, otherwise there is nothing to fold
      -- (e.g. `def f(\n):` has no line between `def` and `):`).
      if colon_row - 1 > definition_row then
        table.insert(ranges, foldingrange.new(definition_row, colon_row - 1, nil, nil, "header"))
      end
      -- Fold B: starts on the `):` line and runs to the end of the definition, so the
      -- docstring and body fold from the `):` chevron. Needs at least one line after the colon.
      if last_row > colon_row then table.insert(ranges, foldingrange.new(colon_row, last_row, nil, nil, "body")) end
    end
  end
  -- ufo expects ranges ordered by start line
  foldingrange.sortRanges(ranges)
  return ranges
end

-- ufo provider function, registered through `provider_selector` in lua/plugins/folding.lua.
-- The stock treesitter call raises UfoFallbackException when the buffer has no parser; we let
-- it propagate so ufo then uses the next provider in the list ("indent").
function M.get_folds(bufnr)
  if require("user.large_files").is_too_large(bufnr) then return {} end
  local ranges = require("ufo.provider.treesitter").getFolds(bufnr)
  if vim.bo[bufnr].filetype == "python" then ranges = split_multiline_python_headers(bufnr, ranges) end
  return ranges
end

-- Returns a list parallel to `ranges` with each range's nesting depth (1 = outermost).
-- NOTE: sorts `ranges` in place (by start line, then larger ranges first), so the returned
-- indexes refer to the sorted order. A range is nested in another when it starts before the
-- enclosing range ends; `open_end_lines` is a stack of the end lines of the enclosing ranges.
local function nesting_level_of_each_range(ranges)
  table.sort(ranges, function(first, second)
    if first.startLine ~= second.startLine then return first.startLine < second.startLine end
    return first.endLine > second.endLine
  end)
  local levels = {}
  local open_end_lines = {}
  for index, range in ipairs(ranges) do
    -- Pop enclosing ranges that already ended before this one starts
    while #open_end_lines > 0 and open_end_lines[#open_end_lines] < range.startLine do
      table.remove(open_end_lines)
    end
    levels[index] = #open_end_lines + 1
    table.insert(open_end_lines, range.endLine)
  end
  return levels
end

-- Close only the folds at nesting level `level` (1 = outermost), leaving other levels as they
-- are. ufo's own closeFoldsWith(n) closes everything deeper than n, which is not what we want.
-- Mapped to z1..z7 in lua/plugins/folding.lua.
function M.close_level(level)
  local bufnr = vim.api.nvim_get_current_buf()
  -- Use the same ranges ufo shows; if treesitter is unavailable, mirror ufo's indent fallback
  local provider_ok, ranges = pcall(M.get_folds, bufnr)
  if not provider_ok then ranges = require("ufo.provider.indent").getFolds(bufnr) end
  -- Copy so the in-place sort above never touches ufo's cached ranges
  ranges = vim.deepcopy(ranges)

  local levels = nesting_level_of_each_range(ranges)
  local saved_cursor = vim.api.nvim_win_get_cursor(0)
  for index, range in ipairs(ranges) do
    local start_line = range.startLine + 1
    -- zc on an already closed fold would close its parent instead, so skip closed ones
    -- (foldclosed returns -1 when the line is not inside a closed fold).
    if levels[index] == level and vim.fn.foldclosed(start_line) == -1 then
      -- Put the cursor on the fold's first line so `zc` targets exactly this fold
      vim.api.nvim_win_set_cursor(0, { start_line, 0 })
      pcall(vim.cmd, "normal! zc")
    end
  end
  -- Closing folds can move the cursor to a fold start; put it back where the user was
  vim.api.nvim_win_set_cursor(0, saved_cursor)
end

return M
