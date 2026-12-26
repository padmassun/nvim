-- https://github.com/lukas-reineke/headlines.nvim

return function(c)
  return {
    Dash = { fg = c.dim_text, bold = true },
    Quote = { link = "@markup.strong" },
    CodeBlock = { bg = c.surface },
    Headline = { link = "Headline1" },
    Headline1 = { fg = c.red, bg = c.selected },
    Headline2 = { fg = c.orange, bg = c.selected },
    Headline3 = { fg = c.yellow, bg = c.selected },
    Headline4 = { fg = c.green, bg = c.selected },
    Headline5 = { fg = c.blue, bg = c.selected },
    Headline6 = { fg = c.purple, bg = c.selected },

    -- From tokyonight
    Headline7 = { bg = c.tint(c.orange, 0.05) },
    Headline8 = { bg = c.tint(c.red, 0.05) },
  }
end
