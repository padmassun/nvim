-- A searchable list with a preview, for things to open, accept or reject. The window is the picker of snacks.nvim, with
-- the look from lua/plugins/snacks.lua.
--
-- open {
--   title        text, or a function that returns it
--   items        function() that returns the list. Each item is a table with "text", which is what a search looks in,
--                and "name", the title of its preview. With "path", the status line shows that file
--   format       function(item, picker) that returns how its line looks: { { text, highlight }, ... }
--   open         function(item, close) for Enter. Call close() first when it shows something else
--
--   The preview, only made for the selected item. One of:
--   diff         function(item) that returns a diff of the file "name"
--   preview      function(item) that returns { text, ft, line }
--   draw         function(item, buffer, window), to fill the preview itself
--
--   accept, stage, reject, undo        functions(item, close) for a, s, d or r, and u
--   accept_all, stage_all, reject_all  functions(item, close) for A, S, and D or R
--   enter        what Enter does, for the help (?). Without it: "Open it"
--   keys         more keys, or other ones for the above: { key, what it does, function(item, close), in_search = true,
--                label = "..." }. With in_search, the key also works while you type a search. The label is its name in
--                the help, or false to leave it out
--   signs        what the signs in the lines mean, for the help: { { sign, highlight }, meaning }
--   selected     function(item) that returns true for the item to select, when the list opens and after each key
--   keep_order   true: a search does not put the best match first
--   search_enter "list": Enter in the search goes to the list, and does not open the item
--   when_empty   function(), called after the last item is gone and the list has closed
--   when_closed  function(), called each time the list closes
-- }
-- It returns the picker. All but title, items and format are optional. After a key, the list is made again.

local M = {}

local FILE_NAME_LINES = 3 -- that snacks puts above a diff

local diff_marks = vim.api.nvim_create_namespace "user_answer_list_diff"

local answers = {
  { "a", "Accept", "accept" },
  { "s", "Stage and accept", "stage" },
  { "d", "Deny", "reject" },
  { "r", "Reject, the same as d", "reject" },
  { "A", "Accept all", "accept_all" },
  { "S", "Stage and accept all", "stage_all" },
  { "D", "Deny all", "reject_all" },
  { "R", "Reject all, the same as D", "reject_all" },
  { "u", "Undo", "undo" },
}

-- The help (?) of all lists, also those that are not opened here (lua/plugins/snacks.lua). Only the useful keys: the
-- picker has many more, and those work too.
function M.show_keys(picker)
  local own = picker.opts.help_keys
  local sections = {}
  if own and #own > 0 then table.insert(sections, { "This list", own }) end
  if vim.tbl_contains({ "smart", "files", "grep" }, picker.opts.source) then
    table.insert(sections, {
      "Files",
      {
        { { "<C-v>" }, "Open it in a split to the right", nil, "Ctrl+V" },
        { { "<C-s>" }, "Open it in a split below", nil, "Ctrl+S" },
        { { "<M-i>" }, "Show files that Git ignores, or not", nil, "Alt+I" },
      },
    })
  end
  table.insert(sections, {
    "All lists",
    {
      { { "<CR>" }, picker.opts.help_enter or "Choose it", nil, "Enter" },
      { { "/" }, "Search, and back to the list" },
      own and { { "<Tab>" }, "Go to the preview and back", nil, "Tab" }
        or { { "<M-w>" }, "Go to the next part", nil, "Alt+W" },
      { { "<C-f>", "<C-b>" }, "Scroll the preview", nil, "Ctrl+F, B" },
      { { "q", "<Esc>" }, "Close", nil, "q  Esc" },
    },
  })

  if picker.opts.help_signs then
    local signs = vim.tbl_map(
      function(sign) return { { sign[1][1] }, sign[2], highlight = sign[1][2] } end,
      picker.opts.help_signs
    )
    table.insert(sections, { "Signs", signs })
  end

  local focused, auto_close = vim.api.nvim_get_current_win(), picker.opts.auto_close
  picker.opts.auto_close = false -- else it closes when the help gets the cursor
  require("user.panels").show_keys({}, sections, function()
    if vim.api.nvim_win_is_valid(focused) then vim.api.nvim_set_current_win(focused) end
    vim.schedule(function()
      picker.opts.auto_close = auto_close
      vim.cmd.stopinsert() -- the search field starts typing when it gets the cursor
    end)
  end)
end

-- The bottom line of the list: "Accept  Stage  Deny  Undo  ? keys", with the key marked in each word
local function add_answers(layout, options)
  local footer = { { " " } }
  for _, answer in ipairs(answers) do
    local key, word = answer[1], answer[2]:match "^%a+"
    if options[answer[3]] and key == key:lower() and key ~= "r" then -- r is the same as d
      table.insert(footer, { word:sub(1, 1), "WhichKey" })
      table.insert(footer, { word:sub(2) .. "  " })
    end
  end
  if #footer == 1 then return end
  table.insert(footer, { "? keys " })
  local function add_to_list(box)
    if box.win == "list" then box.footer = footer end
    for _, part in ipairs(box) do
      add_to_list(part)
    end
  end
  add_to_list(layout.layout)
end

local function show_diff(context, text)
  local item, show = context.item, require("snacks").picker.preview
  if not text:find "@@" then -- such as a binary file
    item.preview = { text = text }
    return show.preview(context)
  end
  -- snacks reads the language for the colors from the path
  local header = ("diff --git a/%s b/%s\n--- a/%s\n+++ b/%s\n"):gsub("%%s", function() return item.name end)

  -- Without the file name and the boxes that snacks adds: the name is the title of the preview already. Only a line
  -- between two changed parts.
  local differ, highlight = require "snacks.picker.util.diff", require("snacks").picker.highlight
  local block = differ.get_diff(header .. text).blocks[1]
  local lines = {}
  local divider = { { ("─"):rep(vim.o.columns), "PanelNumber" } }
  for index, part in ipairs(block.hunks) do
    if index > 1 then table.insert(lines, { { col = 0, virt_text = divider, virt_text_win_col = 0 } }) end
    local file = vim.tbl_extend("force", block, { hunks = { part } })
    local part_lines = differ.format({ blocks = { file } }, { hunk_header = false })
    vim.list_extend(lines, part_lines, FILE_NAME_LINES + 1)
  end
  highlight.render(context.preview:scratch(), diff_marks, lines)
  require("snacks").util.wo(context.win, context.picker.opts.previewers.diff.wo)
end

function M.open(options)
  require "user.claude_inline_view" -- has the colors of the diff
  require("user.panels").set_colors()
  local function title() return type(options.title) == "function" and options.title() or options.title end

  local function select_wanted(picker)
    if picker.closed or not options.selected then return end
    for index = 1, picker.list:count() do
      if options.selected(picker.list:get(index)) then return picker.list:view(index) end
    end
  end

  -- The list again, with the cursor on the same line
  local function reload(picker)
    if #options.items() == 0 then
      picker:close()
      if options.when_empty then options.when_empty() end
      return
    end
    picker.title = title()
    picker.list:set_target()
    picker:find { on_done = function() select_wanted(picker) end }
  end

  local all_keys = vim.list_slice(options.keys or {})
  for _, answer in ipairs(answers) do
    if options[answer[3]] then table.insert(all_keys, { answer[1], answer[2], options[answer[3]] }) end
  end
  -- Tab goes to the preview and back. In snacks it marks several items, which these lists do not use.
  local actions = {}
  local list_keys = { ["<Tab>"] = { "focus_preview", desc = "Go to the preview" } }
  local search_keys = { ["<Tab>"] = { "focus_list", desc = "Go to the list", mode = { "n", "i" } } }
  local preview_keys = {
    ["<Tab>"] = { "focus_list", desc = "Go to the list" },
    ["?"] = { "toggle_help_list", desc = "Show the keys" },
  }
  local help_keys = {}
  for index, key in ipairs(all_keys) do
    local lhs, description, run = unpack(key)
    local name = "list_key_" .. index
    actions[name] = function(picker, item)
      run(item, function() picker:close() end)
      if not picker.closed then reload(picker) end
    end
    if key.label ~= false then table.insert(help_keys, { { lhs }, description, nil, key.label }) end
    list_keys[lhs] = { name, desc = description, nowait = not lhs:find "^<Leader>" }
    if key.in_search then search_keys[lhs] = { name, desc = description, mode = { "n", "i" } } end
  end
  if options.search_enter == "list" then search_keys["<CR>"] = { "focus_list", mode = { "n", "i" } } end

  return require("snacks").picker.pick {
    title = title(),
    layout = { config = function(layout) add_answers(layout, options) end },
    finder = options.items,
    format = options.format,
    focus = "list",
    help_keys = help_keys,
    help_signs = options.signs,
    help_enter = options.enter or "Open it",
    sort = { fields = options.keep_order and { "idx" } or { "score:desc", "idx" } },
    preview = function(context)
      local item, preview = context.item, context.preview
      preview:set_title(item.name)
      if options.draw then
        preview:scratch()
        return options.draw(item, context.buf, context.win)
      elseif options.diff then
        return show_diff(context, options.diff(item) or "")
      end
      item.preview = options.preview and options.preview(item) or { text = "" }
      item.pos = { item.preview.line or 1, 0 }
      preview:wo { number = item.preview.ft ~= nil }
      return require("snacks").picker.preview.preview(context)
    end,
    confirm = function(picker, item)
      if item and options.open then options.open(item, function() picker:close() end) end
    end,
    on_show = function(picker)
      vim.schedule(function() select_wanted(picker) end)
    end,
    on_close = options.when_closed and function() vim.schedule(options.when_closed) end or nil,
    actions = actions,
    win = {
      list = { keys = list_keys },
      input = { keys = search_keys },
      preview = { keys = preview_keys },
    },
  }
end

return M
