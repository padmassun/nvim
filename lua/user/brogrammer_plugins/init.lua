-- The colors of plugins for colors/brogrammer.lua, with one file for each plugin.
--
-- Ported from catppuccin (https://github.com/catppuccin/nvim, MIT, see LICENSE-catppuccin), which has them in
-- lua/catppuccin/groups/integrations. What only tokyonight has was added from its lua/tokyonight/groups
-- (https://github.com/folke/tokyonight.nvim, Apache 2.0, see LICENSE-tokyonight). The colors of both are replaced by
-- ours, and for the plugins of this config the files also have our own choices.
--
-- To support another plugin, add a file that returns function(c), like the others. `c` has the names below.

local colors = require "user.brogrammer_colors"
local ui = colors.ui

-- Plugins that draw in the code get the colors of the code. The others get those of the interface.
-- stylua: ignore
local in_code = {
  "beacon", "blink_indent", "blink_pairs", "copilot_vim", "dap", "flash", "gitgutter", "gitsigns", "headlines", "hop",
  "illuminate", "indent_blankline", "leap", "lightspeed", "markview", "nvim_surround", "pounce", "rainbow_delimiters",
  "render_markdown", "sandwich", "signify", "treesitter_context", "ts_rainbow", "ts_rainbow2", "ufo", "vim_sneak",
  "vimwiki", "ale", "codeium", "indentmini", "scrollbar", "sidekick", "smear_cursor", "supermaven", "yanky",
}

local shared = {
  background = colors.background, -- of the editor; also for dark text on a bright color
  surface = ui.background, -- of windows, menus and lists
  dark_surface = ui.dark_background,
  selected = ui.selected,
  border = ui.border, -- also for faint text
  dim_text = ui.dim_text,
  tint = colors.tint, -- tint(color, amount) mixes a color into the background
  -- Only for what belongs to the editor
  gutter = colors.gutter,
  current_line = colors.current_line,
  line_number = colors.line_number,
  comment = colors.comment,
  removed = colors.removed,
  changed = colors.changed,
}

local interface_colors = vim.tbl_extend("error", {
  text = ui.text,
  red = ui.pink,
  orange = ui.orange,
  yellow = ui.yellow,
  green = ui.green,
  blue = ui.blue,
  purple = ui.purple,
}, shared)

local code_colors = vim.tbl_extend("error", {
  text = colors.text,
  red = colors.red,
  orange = colors.orange,
  yellow = colors.yellow,
  green = colors.green,
  blue = colors.blue,
  purple = colors.purple,
}, shared)

local groups = {}
local folder = vim.fs.dirname(debug.getinfo(1, "S").source:sub(2))
for file in vim.fs.dir(folder) do
  local name = file:match "^(.+)%.lua$"
  if name and name ~= "init" then
    local palette = vim.list_contains(in_code, name) and code_colors or interface_colors
    for group, color in pairs(require("user.brogrammer_plugins." .. name)(palette)) do
      groups[group] = color
    end
  end
end

return groups
