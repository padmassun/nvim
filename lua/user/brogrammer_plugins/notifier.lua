-- https://github.com/vigoux/notifier.nvim

return function(c)
  return {
    NotifierIcon = { fg = c.purple },
    NotifierContent = { fg = c.dim_text, blend = 0, italic = true },
    NotifierContentDim = { fg = c.border, blend = 0, italic = true },
  }
end
