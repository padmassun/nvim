-- https://github.com/folke/trouble.nvim

return function(c)
  return {
    TroubleText = { fg = c.green },
    TroubleCount = { fg = c.purple, bg = c.selected },
    TroubleNormal = { fg = c.text, bg = c.dark_surface },
    TroubleNormalNC = { link = "TroubleNormal" },
  }
end
