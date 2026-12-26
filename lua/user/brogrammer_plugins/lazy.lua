-- https://github.com/folke/lazy.nvim

return function(c)
  return {
    LazyProgressDone = { fg = c.green, bold = true },
    LazyProgressTodo = { fg = c.selected, bold = true },
  }
end
