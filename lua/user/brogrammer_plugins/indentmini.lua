-- https://github.com/nvimdev/indentmini.nvim
-- From tokyonight

return function(c)
  return {
    IndentLine = { fg = c.selected, nocombine = true },
    IndentLineCurrent = { fg = c.border, nocombine = true },
  }
end
