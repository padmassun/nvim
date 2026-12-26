-- https://github.com/mason-org/mason.nvim

return function(c)
  return {
    MasonHeader = { fg = c.background, bg = c.purple, bold = true },
    MasonHeaderSecondary = { fg = c.background, bg = c.blue, bold = true },
    MasonHighlight = { fg = c.green },
    MasonHighlightBlock = { fg = c.background, bg = c.green },
    MasonHighlightBlockBold = { fg = c.background, bg = c.blue, bold = true },
    MasonHighlightSecondary = { fg = c.purple },
    MasonHighlightBlockSecondary = { fg = c.background, bg = c.blue },
    MasonHighlightBlockBoldSecondary = { fg = c.background, bg = c.purple, bold = true },
    MasonMuted = { fg = c.border },
    MasonMutedBlock = { fg = c.background, bg = c.border },
    MasonMutedBlockBold = { fg = c.background, bg = c.yellow, bold = true },
    MasonError = { fg = c.red },
    MasonHeading = { fg = c.purple, bold = true },
  }
end
