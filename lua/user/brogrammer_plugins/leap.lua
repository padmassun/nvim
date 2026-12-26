-- https://github.com/ggandor/leap.nvim

return function(c)
  return {
    LeapMatch = { fg = c.green, nocombine = true, underline = true },
    LeapLabel = { fg = c.background, bg = c.green, nocombine = true },
    LeapBackdrop = { fg = "NONE" },
  }
end
