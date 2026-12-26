-- https://github.com/nvim-zh/colorful-winsep.nvim

return function(c)
  return {
    ColorfulWinSep = { fg = c.red, bg = c.background },
    NvimSeparator = { link = "ColorfulWinSep" },
  }
end
