-- tokyonight, with a transparent background so that the terminal shows through. Not the default, which is
-- colors/brogrammer.lua (set in init.lua). To try this one: :colorscheme tokyonight

local white = "#F2F3F5"

-- These replace the theme's colors for a group completely
local overrides = {
  DiagnosticVirtualTextHint = { fg = white },
  DiagnosticVirtualTextWarn = { fg = "#e0af68" },
  DiagnosticVirtualTextInfo = { fg = "#9ece6a" },
  DiagnosticVirtualTextError = { fg = "#bd2c00" },
  DiffChange = { fg = white, bg = "#050a30" },
  DiffDelete = { fg = white, bg = "#bd2c00" },
  Search = { fg = "red" },
  IncSearch = { fg = "red" },
}

local white_on_transparent =
  { "FloatTitle", "WinSeparator", "StatusLine", "StatusLineNC", "StatusLineTerm", "StatusLineTermNC" }
for _, group in ipairs(white_on_transparent) do
  overrides[group] = { fg = white }
end

-- stylua: ignore
local transparent = {
  "Normal", "NormalNC", "NormalSB", "NormalFloat", "FloatBorder", "SignColumn", "FoldColumn", "WinBar", "WinBarNC",
  "QuickFixLine", "TabLine", "TabLineSel", "TabLineFill", "CursorLine", "CursorLineNr", "ColorColumn",
  "Pmenu", "PmenuSbar", "PmenuThumb",
}
for _, group in ipairs(transparent) do
  overrides[group] = { bg = "NONE" }
end

---@type LazySpec
return {
  "folke/tokyonight.nvim",
  lazy = true, -- :colorscheme loads it
  opts = {
    on_highlights = function(highlights)
      for group, colors in pairs(overrides) do
        highlights[group] = colors
      end
    end,
  },
}
