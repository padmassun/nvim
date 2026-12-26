-- https://github.com/folke/which-key.nvim

return function(c)
  return {
    WhichKey = { fg = c.red },
    WhichKeyBorder = { link = "FloatBorder" },
    WhichKeyGroup = { fg = c.blue },
    WhichKeySeparator = { fg = c.border },
    WhichKeyDesc = { fg = c.text },
    WhichKeyValue = { fg = c.dim_text },

    -- From tokyonight
    WhichKeyNormal = { bg = c.surface },
  }
end
