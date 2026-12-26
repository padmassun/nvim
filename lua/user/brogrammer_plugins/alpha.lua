-- https://github.com/goolord/alpha-nvim

return function(c)
  return {
    AlphaShortcut = { fg = c.green },
    AlphaHeader = { fg = c.blue },
    AlphaHeaderLabel = { fg = c.orange },
    AlphaButtons = { fg = c.purple },
    AlphaFooter = { fg = c.yellow, italic = true },
  }
end
