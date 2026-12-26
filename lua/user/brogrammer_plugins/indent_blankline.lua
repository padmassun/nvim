-- https://github.com/lukas-reineke/indent-blankline.nvim

return function(c)
  return {
    IblIndent = { fg = c.selected },
    IblScope = { fg = c.dim_text },

    -- From tokyonight
    IndentBlanklineChar = { fg = c.selected, nocombine = true },
    IndentBlanklineContextChar = { fg = c.border, nocombine = true },
  }
end
