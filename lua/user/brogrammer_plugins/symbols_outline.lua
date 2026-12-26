-- https://github.com/simrat39/symbols-outline.nvim

return function(c)
  return {
    FocusedSymbol = { fg = c.yellow, bg = "NONE" },
    OutlineCurrent = { link = "FocusedSymbol" },
  }
end
