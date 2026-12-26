-- https://github.com/hadronized/hop.nvim

return function(c)
  return {
    HopNextKey = { fg = c.orange, bg = c.background, bold = true, underline = true },
    HopNextKey1 = { fg = c.blue, bg = c.background, bold = true },
    HopNextKey2 = { fg = c.blue, bg = c.background, bold = true, italic = true },
    HopUnmatched = { fg = c.border, bg = c.background },
  }
end
