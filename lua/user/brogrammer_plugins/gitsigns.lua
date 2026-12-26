-- https://github.com/lewis6991/gitsigns.nvim

return function(c)
  return {
    GitSignsAdd = { fg = c.green, bg = c.gutter },
    GitSignsChange = { fg = c.purple, bg = c.gutter },
    GitSignsDelete = { fg = c.red, bg = c.gutter },
    GitSignsCurrentLineBlame = { fg = c.border },
    GitSignsAddPreview = { link = "DiffAdd" },
    GitSignsDeletePreview = { bg = c.removed },
    GitSignsAddInline = { bg = c.tint(c.green, 0.36) },
    GitSignsDeleteInline = { bg = c.tint(c.red, 0.36) },
    GitSignsChangeInline = { bg = c.tint(c.blue, 0.14) },
    GitSignsDeleteVirtLn = { bg = c.removed },
    GitSignsDiffStaged = { fg = c.dim_text },
  }
end
