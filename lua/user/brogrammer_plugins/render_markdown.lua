-- https://github.com/MeanderingProgrammer/render-markdown.nvim

return function(c)
  return {
    RenderMarkdownCode = { bg = c.surface },
    RenderMarkdownCodeInline = { bg = c.selected },
    RenderMarkdownBullet = { fg = c.blue },
    RenderMarkdownTableHead = { fg = c.blue },
    RenderMarkdownTableRow = { fg = c.purple },
    RenderMarkdownSuccess = { fg = c.green },
    RenderMarkdownInfo = { fg = c.blue },
    RenderMarkdownHint = { fg = c.blue },
    RenderMarkdownWarn = { fg = c.yellow },
    RenderMarkdownError = { fg = c.red },
    RenderMarkdownH1 = { fg = c.red },
    RenderMarkdownH1Bg = { bg = c.tint(c.red, 0.095) },
    RenderMarkdownH2 = { fg = c.orange },
    RenderMarkdownH2Bg = { bg = c.tint(c.orange, 0.095) },
    RenderMarkdownH3 = { fg = c.yellow },
    RenderMarkdownH3Bg = { bg = c.tint(c.yellow, 0.095) },
    RenderMarkdownH4 = { fg = c.green },
    RenderMarkdownH4Bg = { bg = c.tint(c.green, 0.095) },
    RenderMarkdownH5 = { fg = c.blue },
    RenderMarkdownH5Bg = { bg = c.tint(c.blue, 0.095) },
    RenderMarkdownH6 = { fg = c.purple },
    RenderMarkdownH6Bg = { bg = c.tint(c.purple, 0.095) },

    -- From tokyonight
    RenderMarkdownDash = { fg = c.orange },
    RenderMarkdownH1Fg = { fg = c.red, bold = true },
    RenderMarkdownH2Fg = { fg = c.orange, bold = true },
    RenderMarkdownH3Fg = { fg = c.yellow, bold = true },
    RenderMarkdownH4Fg = { fg = c.green, bold = true },
    RenderMarkdownH5Fg = { fg = c.blue, bold = true },
    RenderMarkdownH6Fg = { fg = c.purple, bold = true },
    RenderMarkdownH7Bg = { bg = c.tint(c.orange, 0.1) },
    RenderMarkdownH7Fg = { fg = c.orange, bold = true },
    RenderMarkdownH8Bg = { bg = c.tint(c.red, 0.1) },
    RenderMarkdownH8Fg = { fg = c.red, bold = true },
  }
end
