-- https://github.com/rlane/pounce.nvim

return function(c)
  return {
    PounceMatch = { fg = c.background, bg = c.green, bold = true },
    PounceGap = { fg = c.background, bg = c.tint(c.green, 0.7), bold = true },
    PounceAccept = { fg = c.background, bg = c.orange, bold = true },
    PounceAcceptBest = { fg = c.background, bg = c.blue, bold = true },
  }
end
