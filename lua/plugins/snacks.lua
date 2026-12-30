-- Small tools that other parts of this config use: the lists and the floating window of Claude, messages that
-- disappear by themselves, the lazygit window, fast opening of very large files, the indent lines, and marking the other
-- uses of the word under the cursor. Everything else in snacks.nvim stays off.

-- The look of all lists: the search and the list, with the preview beside it or, in a narrow Neovim, below it
local function list_layout(is_narrow)
  local list = {
    box = "vertical",
    width = not is_narrow and 0.4 or nil,
    { win = "input", height = 1, border = "single", title = " Search (/) ", title_pos = "left" },
    {
      win = "list",
      border = "single",
      title = "{title} {live} {flags}",
      title_pos = "left",
      footer = " ? keys ",
      footer_pos = "left",
    },
  }
  local preview =
    { win = "preview", border = "single", title = "{preview}", title_pos = "left", height = is_narrow and 0.5 or nil }
  return {
    layout = {
      box = is_narrow and "vertical" or "horizontal",
      backdrop = false,
      width = 0.9,
      height = 0.8,
      list,
      preview,
    },
  }
end

-- A yellow border around the part of a list that has the cursor
local function mark_active_part()
  local function is_part_of_list() return vim.bo.filetype:find "^snacks_picker_" or vim.w.snacks_picker_preview end
  local group = vim.api.nvim_create_augroup("user_list_border", { clear = true })
  vim.api.nvim_create_autocmd({ "WinEnter", "FileType" }, {
    group = group,
    callback = function()
      if not is_part_of_list() or vim.wo.winhighlight:find "PanelActive" then return end
      local border = vim.api.nvim_win_get_config(0).border
      if type(border) ~= "table" or border[4] == "" then return end -- only a line, as in a short question
      require("user.panels").set_colors()
      vim.wo.winhighlight = vim.wo.winhighlight:gsub("FloatBorder:%w+", "FloatBorder:PanelActive")
    end,
  })
  vim.api.nvim_create_autocmd("WinLeave", {
    group = group,
    callback = function()
      if is_part_of_list() then vim.wo.winhighlight = vim.wo.winhighlight:gsub("PanelActive", "FloatBorder") end
    end,
  })
end

local function show_keys(picker) require("user.answer_list").show_keys(picker) end

---@type LazySpec
return {
  "folke/snacks.nvim",
  lazy = false,
  priority = 900,
  init = mark_active_part,
  keys = {
    {
      "<Leader>gg",
      function()
        if vim.fn.executable "lazygit" == 0 then
          vim.notify("lazygit is not installed, see README.md", vim.log.levels.WARN)
          return
        end
        require("snacks").lazygit()
      end,
      desc = "Open lazygit",
    },
    { "]r", function() require("snacks").words.jump(vim.v.count1) end, desc = "Next use of this word" },
    { "[r", function() require("snacks").words.jump(-vim.v.count1) end, desc = "Previous use of this word" },
  },
  opts = {
    -- In the colors of the theme. "e" in lazygit opens the file in this Neovim.
    lazygit = {
      theme = {
        optionsTextColor = { fg = "Normal" }, -- the keys in the bottom line
        cherryPickedCommitFgColor = { fg = "Cursor" }, -- dark, to be readable on orange
        -- snacks changes color 241 of the terminal itself, also for other programs. Without a color, it does not.
        [241] = { fg = "UserNoColor" },
      },
      win = {
        border = "single",
        backdrop = false,
        keys = { term_normal = false }, -- pressing Esc twice goes back twice in lazygit
      },
    },
    bigfile = { enabled = true }, -- no treesitter, folds and language servers in very large files
    picker = {
      enabled = true,
      ui_select = true,
      on_change = function() require("user.shown_path").refresh() end,
      win = { preview = { wo = { foldcolumn = "0" } } },
      actions = { toggle_help_list = show_keys, toggle_help_input = show_keys },
      layouts = { panels = list_layout(false), panels_narrow = list_layout(true) },
      layout = { preset = function() return vim.o.columns >= 100 and "panels" or "panels_narrow" end },
    },
    notifier = { enabled = true },
    -- A color for each level, and brighter for the block with the cursor. The colors are in
    -- lua/user/brogrammer_plugins/snacks.lua.
    indent = {
      enabled = true,
      animate = { enabled = false },
      indent = { char = "▏", hl = { "SnacksIndent1", "SnacksIndent2", "SnacksIndent3", "SnacksIndent4" } },
      scope = {
        char = "▏",
        hl = { "SnacksIndentScope1", "SnacksIndentScope2", "SnacksIndentScope3", "SnacksIndentScope4" },
      },
    },
    words = { enabled = true },
  },
}
