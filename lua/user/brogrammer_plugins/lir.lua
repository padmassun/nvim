-- https://github.com/tamago324/lir.nvim

return function(c)
  return {
    LirFloatNormal = { fg = c.text, bg = c.surface },
    LirFloatBorder = { fg = c.border },
    LirFloatCursorLine = { link = "CursorLine" },
    LirDir = { fg = c.blue },
    LirSymLink = { fg = c.purple },
    LirEmptyDirText = { fg = c.blue },
    LirFloatCurdirWindowNormal = { fg = c.text },
    LirFloatCurdirWindowDirName = { fg = c.purple, bold = true },
  }
end
