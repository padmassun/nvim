-- https://github.com/folke/sidekick.nvim
-- From tokyonight

return function(c)
  return {
    SidekickDiffAdd = { link = "DiffAdd" },
    SidekickDiffContext = { link = "DiffChange" },
    SidekickDiffDelete = { link = "DiffDelete" },
    SidekickSignAdd = { fg = c.green },
    SidekickSignChange = { fg = c.purple },
    SidekickSignDelete = { fg = c.red },
  }
end
