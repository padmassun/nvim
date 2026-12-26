-- https://github.com/folke/flash.nvim

return function(c)
  return {
    FlashBackdrop = { fg = c.border },
    FlashLabel = { fg = c.green, bg = c.background, bold = true },
    FlashMatch = { fg = c.purple, bg = c.background },
    FlashCurrent = { fg = c.orange, bg = c.background },
    FlashPrompt = { link = "NormalFloat" },
  }
end
