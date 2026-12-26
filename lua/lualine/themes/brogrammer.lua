-- The status line for colors/brogrammer.lua, in its interface colors. lualine finds this file by the name of
-- the color scheme.

local ui = require("user.brogrammer_colors").ui

local function mode(color)
  return {
    a = { fg = ui.background, bg = color, gui = "bold" },
    b = { fg = ui.text, bg = ui.selected },
    c = { fg = ui.text, bg = ui.background },
  }
end

local inactive = { fg = ui.border, bg = ui.background }

return {
  normal = mode(ui.green),
  insert = mode(ui.blue),
  visual = mode(ui.purple),
  replace = mode(ui.pink),
  command = mode(ui.yellow),
  terminal = mode(ui.orange),
  inactive = { a = inactive, b = inactive, c = inactive },
}
