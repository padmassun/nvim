-- https://github.com/nvim-telescope/telescope.nvim

return function(c)
  return {
    TelescopeBorder = { link = "FloatBorder" },
    TelescopeNormal = { link = "NormalFloat" },
    TelescopePreviewNormal = { link = "TelescopeNormal" },
    TelescopePromptNormal = { link = "TelescopeNormal" },
    TelescopeResultsNormal = { link = "TelescopeNormal" },
    TelescopeTitle = { link = "FloatTitle" },
    TelescopeSelectionCaret = { fg = c.orange, bg = c.selected },
    TelescopeSelection = { fg = c.orange, bg = c.selected, bold = true },
    TelescopeMatching = { fg = c.blue },
    TelescopePromptPrefix = { fg = c.orange },

    -- From tokyonight
    TelescopePromptBorder = { fg = c.orange, bg = c.surface },
    TelescopePromptTitle = { fg = c.orange, bg = c.surface },
    TelescopeResultsComment = { fg = c.border },
  }
end
