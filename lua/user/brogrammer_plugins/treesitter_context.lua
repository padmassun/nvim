-- https://github.com/nvim-treesitter/nvim-treesitter-context

return function(c)
  return {
    TreesitterContext = { fg = c.text, bg = c.surface },
    TreesitterContextBottom = { sp = c.selected, underline = true },
    TreesitterContextLineNumber = { fg = c.border, bg = c.surface },
  }
end
