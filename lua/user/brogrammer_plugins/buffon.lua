-- https://github.com/francescarpi/buffon.nvim

return function(c)
  return {
    BuffonUnloadedBuffer = { fg = c.border },
    BuffonShortcut = { fg = c.orange },
    BuffonLineActive = { fg = c.blue },
    BuffonUnsavedIndicator = { fg = c.red },
  }
end
