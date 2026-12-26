-- https://github.com/ggandor/lightspeed.nvim

return function(c)
  return {
    LightspeedLabel = { fg = c.red, bold = true, underline = true },
    LightspeedLabelDistant = { fg = c.blue, bold = true, underline = true },
    LightspeedShortcut = { fg = "#ffffff", bg = c.red, bold = true },
    LightspeedMaskedChar = { fg = c.tint(c.purple, 0.7) },
    LightspeedUnlabeledMatch = { fg = c.text, bold = true },
    LightspeedGreyWash = { link = "Comment" },
    LightspeedUniqueChar = { link = "LightspeedUnlabeledMatch" },
    LightspeedOneCharMatch = { link = "LightspeedShortcut" },
    LightspeedPendingOpArea = { link = "IncSearch" },
    LightspeedCursor = { link = "Cursor" },
  }
end
