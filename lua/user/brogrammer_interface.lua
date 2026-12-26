-- The interface around the code for colors/brogrammer.lua: windows, menus, messages and plugins.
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
  Question = { fg = ui.green },

  -- which-key: the popup with your keys
  WhichKey = { fg = ui.pink },
  WhichKeyGroup = { fg = ui.blue },
  WhichKeyDesc = { fg = ui.text },
  WhichKeySeparator = faint,
  WhichKeyValue = dim,

  -- snacks: search lists, input and notifications
  SnacksPickerMatch = { fg = ui.yellow, bold = true },
  SnacksPickerPrompt = { fg = ui.pink },
  SnacksPickerDir = dim,
  SnacksPickerDirectory = { fg = ui.blue },
  SnacksPickerPathHidden = dim,
  SnacksPickerPathIgnored = faint,
  SnacksPickerTotals = dim,
  SnacksPickerTree = faint,
  SnacksPickerComment = dim,
  SnacksPickerDesc = dim,
  SnacksPickerDimmed = faint,
  SnacksPickerSelected = { fg = ui.pink },
  SnacksPickerUnselected = faint,
  SnacksPickerToggle = { fg = ui.background, bg = ui.blue },
  SnacksPickerInputBorder = { fg = ui.orange, bg = ui.background },
  SnacksPickerInputTitle = { fg = ui.orange, bg = ui.background, bold = true },
  SnacksPickerBoxTitle = { fg = ui.orange, bg = ui.background, bold = true },
  SnacksPickerCursorLine = { bg = ui.selected },
  SnacksPickerListCursorLine = { bg = ui.selected },
  SnacksPickerPreviewCursorLine = { bg = ui.selected },
  SnacksPickerPickWin = { fg = ui.text, bg = ui.selected, bold = true },
  SnacksPickerPickWinCurrent = { fg = ui.text, bg = ui.pink, bold = true },
  SnacksInputNormal = surface,
  SnacksInputBorder = { fg = ui.orange, bg = ui.background },
  SnacksInputTitle = { fg = ui.orange, bg = ui.background, bold = true },
  SnacksInputIcon = { fg = ui.blue },
  SnacksFooterKey = { fg = ui.pink, bg = ui.background },
  SnacksFooterDesc = { fg = ui.dim_text, bg = ui.background },

  -- blink.cmp: completion
  BlinkCmpMenu = surface,
  BlinkCmpMenuBorder = surface_border,
  BlinkCmpMenuSelection = { bg = ui.selected },
  BlinkCmpDoc = surface,
  BlinkCmpDocBorder = surface_border,
  BlinkCmpDocSeparator = surface_border,
  BlinkCmpSignatureHelp = surface,
  BlinkCmpSignatureHelpBorder = surface_border,
  BlinkCmpSignatureHelpActiveParameter = { fg = ui.orange, bold = true },
  BlinkCmpLabel = { fg = ui.text },
  BlinkCmpLabelMatch = { fg = ui.yellow, bold = true },
  BlinkCmpLabelDeprecated = { fg = ui.border, strikethrough = true },
  BlinkCmpLabelDetail = dim,
  BlinkCmpLabelDescription = dim,
  BlinkCmpSource = dim,

  -- neo-tree: the file tree
  NeoTreeNormal = surface,
  NeoTreeNormalNC = surface,
  NeoTreeEndOfBuffer = { fg = ui.background, bg = ui.background },
  NeoTreeWinSeparator = surface_border,
  NeoTreeCursorLine = { bg = ui.selected },
  NeoTreeRootName = { fg = ui.green, bold = true },
  NeoTreeDirectoryName = { fg = ui.text },
  NeoTreeDirectoryIcon = { fg = ui.blue },
  NeoTreeFileName = { fg = ui.text },
  NeoTreeFileNameOpened = { fg = ui.yellow },
  NeoTreeIndentMarker = faint,
  NeoTreeExpander = faint,
  NeoTreeDimText = faint,
  NeoTreeMessage = faint,
  NeoTreeDotfile = dim,
  NeoTreeModified = { fg = ui.orange },
  NeoTreeGitAdded = { fg = ui.green },
  NeoTreeGitStaged = { fg = ui.green },
  NeoTreeGitModified = { fg = ui.orange },
  NeoTreeGitUnstaged = { fg = ui.orange },
  NeoTreeGitUntracked = { fg = ui.purple },
  NeoTreeGitDeleted = { fg = ui.pink },
  NeoTreeGitConflict = { fg = ui.pink, bold = true },
  NeoTreeGitIgnored = faint,
  NeoTreeTitleBar = { fg = ui.background, bg = ui.green, bold = true },
  NeoTreeFloatBorder = surface_border,
  NeoTreeFloatTitle = surface_title,
  NeoTreeTabActive = { fg = ui.text, bg = ui.background, bold = true },
  NeoTreeTabInactive = { fg = ui.dim_text, bg = ui.dark_background },
  NeoTreeTabSeparatorActive = surface_border,
  NeoTreeTabSeparatorInactive = { fg = ui.dark_background, bg = ui.dark_background },

  -- lazy.nvim: the plugin window
  LazyProgressDone = { fg = ui.green, bold = true },
  LazyProgressTodo = { fg = ui.selected, bold = true },

  -- mini.icons: the colors of file icons
  MiniIconsAzure = { fg = ui.blue },
  MiniIconsBlue = { fg = ui.blue },
  MiniIconsCyan = { fg = ui.blue },
  MiniIconsGreen = { fg = ui.green },
  MiniIconsGrey = { fg = ui.dim_text },
  MiniIconsOrange = { fg = ui.orange },
  MiniIconsPurple = { fg = ui.purple },
  MiniIconsRed = { fg = ui.pink },
  MiniIconsYellow = { fg = ui.yellow },
}

-- Notifications, by level
local levels = { Error = ui.pink, Warn = ui.orange, Info = ui.blue, Debug = ui.dim_text, Trace = ui.purple }
for level, color in pairs(levels) do
  groups["SnacksNotifier" .. level] = surface
  groups["SnacksNotifierBorder" .. level] = { fg = color, bg = ui.background }
  groups["SnacksNotifierTitle" .. level] = { fg = color, bg = ui.background, bold = true }
  groups["SnacksNotifierIcon" .. level] = { fg = color }
end

-- The icons for kinds of code in completion (blink.cmp) and symbol lists (snacks)
local kinds = {
  [ui.green] = { "Function", "Method", "Constructor" },
  [ui.blue] = { "Class", "Interface", "Struct", "Enum", "Module", "Namespace", "Package", "TypeParameter", "Folder" },
  [ui.orange] = { "Variable", "Field", "Property", "Reference", "Event" },
  [ui.purple] = { "Constant", "Number", "Boolean", "EnumMember", "Null", "Value", "Unit", "Color" },
  [ui.yellow] = { "String", "Text", "File", "Snippet", "Array", "Object" },
  [ui.pink] = { "Keyword", "Operator", "Key" },
}
for color, names in pairs(kinds) do
  for _, name in ipairs(names) do
    groups["BlinkCmpKind" .. name] = { fg = color }
    groups["SnacksPickerIcon" .. name] = { fg = color }
  end
end

return groups
