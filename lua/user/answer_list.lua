-- A searchable list with a preview, to accept or reject what is in it. The window is the picker of snacks.nvim, with the
-- look from lua/plugins/snacks.lua.
--
-- open {
--   title        text, or a function that returns it
--   items        function() that returns the list. Each item is a table with "text", which is what a search looks in,
--                and "name", the path of its file
--   format       function(item) that returns how its line looks: { { text, highlight }, ... }
--   diff         function(item) that returns what the preview shows. Only called for the selected item
--   open         function(item, close) for Enter. Call close() first when it shows something else
--   accept, reject, undo          functions(item) for a, d and u
--   accept_all, reject_all        functions() for A and D
--   when_empty   function(), called after the last item is gone and the list has closed
-- }
-- It returns the picker. All but title, items and format are optional. A key only exists when its function is given.

local M = {}

-- { key, option, what it does, whether it needs an item }
local answers = {
  { "a", "accept", "Accept", true },
  { "d", "reject", "Reject", true },
  { "A", "accept_all", "Accept all" },
  { "D", "reject_all", "Reject all" },
  { "u", "undo", "Undo" },
}

function M.open(options)
  require "user.claude_inline_view" -- has the colors of the diff
  local function title() return type(options.title) == "function" and options.title() or options.title end

  -- After an answer: the list again, with the cursor on the same line
  local function reload(picker)
    if #options.items() == 0 then
      picker:close()
      if options.when_empty then options.when_empty() end
      return
    end
    picker.title = title()
    picker.list:set_target()
    picker:find()
  end

  local actions, keys = {}, {}
  for _, answer in ipairs(answers) do
    local key, name, description, needs_item = unpack(answer)
    if options[name] then
      actions["answer_" .. name] = function(picker, item)
        if needs_item and not item then return end
        options[name](item)
        reload(picker)
      end
      keys[key] = { "answer_" .. name, desc = description }
    end
  end

  return require("snacks").picker.pick {
    title = title(),
    finder = options.items,
    format = options.format,
    focus = "list",
    sort = { fields = { "score:desc", "idx" } }, -- in the order of the list
    preview = function(context)
      local item = context.item
      local show = require("snacks").picker.preview
      context.preview:set_title(item.name)
      local text = item.diff or options.diff and options.diff(item) or ""
      if not text:find "@@" then -- such as a binary file
        item.preview = { text = text }
        return show.preview(context)
      end
      -- snacks reads the language for the colors from the path
      item.diff = item.diff
        or ("diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n"):gsub("%%s", function() return item.name end) .. text
      return show.diff(context)
    end,
    confirm = function(picker, item)
      if item and options.open then options.open(item, function() picker:close() end) end
    end,
    actions = actions,
    win = { list = { keys = keys } },
  }
end

return M
