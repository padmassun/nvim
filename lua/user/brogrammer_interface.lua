-- The interface around the code for colors/brogrammer.lua: windows, menus and messages.
-- Plugins are in lua/user/brogrammer_plugins/.
-- Uses Monokai colors, see `ui` in brogrammer_colors.lua.

local ui = require("user.brogrammer_colors").ui

local surface = { fg = ui.text, bg = ui.background }
local surface_border = { fg = ui.border, bg = ui.background }
local surface_title = { fg = ui.green, bg = ui.background, bold = true }
local selected = { fg = ui.text, bg = ui.selected }
local dim = { fg = ui.dim_text }
local faint = { fg = ui.border }

local groups = {
  -- Neovim itself
  WinSeparator = faint,
  NormalFloat = surface,
  FloatBorder = surface_border,
  FloatTitle = surface_title,
  FloatFooter = { fg = ui.dim_text, bg = ui.background },
  Pmenu = surface,
  PmenuSel = selected,
  PmenuSbar = { bg = ui.background },
  PmenuThumb = { bg = ui.border },
  PmenuMatch = { fg = ui.yellow, bold = true },
  PmenuMatchSel = { fg = ui.yellow, bold = true },
  WildMenu = selected,
  StatusLine = surface,
  StatusLineNC = { fg = ui.border, bg = ui.background },
  TabLine = { fg = ui.dim_text, bg = ui.dark_background },
  TabLineSel = { fg = ui.text, bg = ui.selected, bold = true },
  TabLineFill = { bg = ui.dark_background },
  WinBar = { fg = ui.text, bg = ui.background, bold = true },
  WinBarNC = { fg = ui.dim_text, bg = ui.background },
  Directory = { fg = ui.blue },
  QuickFixLine = selected,
  qfFileName = { fg = ui.blue },
  qfLineNr = dim,
  ErrorMsg = { fg = ui.pink },
  WarningMsg = { fg = ui.orange },
  MoreMsg = { fg = ui.green },
  ModeMsg = { fg = ui.text },
  OkMsg = { fg = ui.green },
  FloatShadow = { bg = "#000000", blend = 60 },
  FloatShadowThrough = { bg = "#000000", blend = 100 },
  -- Extra cursors (Q). Neovim's own color for them is the yellow of the cursor's trail.
  MCursor = { fg = ui.dark_background, bg = ui.purple },
  MCursorVisual = { fg = ui.dark_background, bg = ui.purple },
  Question = { fg = ui.green },
}

return groups
