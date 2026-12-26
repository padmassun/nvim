-- Colors of the Brogrammer theme for Sublime Text, by Ken Wheeler:
-- https://github.com/kenwheeler/brogrammer-theme
-- Compared with its VS Code version, by gerane:
-- https://marketplace.visualstudio.com/items?itemName=gerane.Theme-Brogrammer
-- and with its Vim version, by Marcio Mazza, which YAML follows:
-- https://github.com/marciomazza/vim-brogrammer-theme
-- The interface around the code (`ui`) has the bright colors of Sublime Text's own Monokai instead.
-- Used by colors/brogrammer.lua, lua/user/brogrammer_interface.lua and lua/lualine/themes/brogrammer.lua.

local colors = {
  background = "#0c0c0c", -- almost black; #1a1a1a in the original
  bright_text = "#ecf0f1", -- the text of the original
  red = "#e74c3c",
  green = "#2ecc71",
  yellow = "#f1c40f",
  blue = "#3498db",
  purple = "#6c71c4",
  orange = "#e67e22",
  white = "#ffffff",
  black = "#000000",
  comment = "#8a8a8a", -- #606060 in the original, which is hard to read, above all on changed lines
  line_number = "#555555",
  gutter = "#141414", -- this and the next are as much lighter than the background as in the original
  current_line = "#1c1c1c",

  ui = {
    background = "#141414", -- these grays are neutral, unlike the greenish ones of Monokai
    dark_background = "#0f0f0f",
    selected = "#2e2e2e",
    border = "#6a6a6a",
    bright_text = "#f8f8f2",
    dim_text = "#a0a0a0",
    pink = "#f92672",
    green = "#a6e22e",
    yellow = "#e6db74",
    orange = "#fd971f",
    blue = "#66d9ef",
    purple = "#ae81ff",
  },
}

-- Mixes a color into the editor background: 0 is only the background, 1 only the color. tokyonight and
-- catppuccin make their quiet backgrounds this way, so they always fit the main colors.
local function tint(color, amount)
  local mixed = "#"
  for start = 2, 6, 2 do
    local from = tonumber(colors.background:sub(start, start + 1), 16)
    local to = tonumber(color:sub(start, start + 1), 16)
    mixed = mixed .. ("%02x"):format(math.floor(from + (to - from) * amount + 0.5))
  end
  return mixed
end

colors.tint = tint
-- The normal text. The number is its brightness: 1 is as bright as in the original.
colors.text = tint(colors.bright_text, 0.8)
colors.ui.text = tint(colors.ui.bright_text, 0.8)
colors.selection = tint(colors.bright_text, 0.15) -- not lighter, or comments and purple become hard to read on it
colors.reference = tint(colors.blue, 0.2)
colors.search = tint(colors.red, 0.45)
-- Not brighter, or the code on them becomes hard to read
colors.added = tint(colors.green, 0.15)
colors.removed = tint(colors.red, 0.2)
colors.changed = tint(colors.purple, 0.15)
colors.changed_text = tint(colors.purple, 0.3)

return colors
