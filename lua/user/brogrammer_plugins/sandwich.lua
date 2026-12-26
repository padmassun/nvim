-- https://github.com/machakann/vim-sandwich

return function(c)
  return {
    OperatorSandwichAdd = { fg = c.background, bg = c.blue },
    OperatorSandwichBuns = { fg = c.background, bg = c.blue },
    OperatorSandwichChange = { fg = c.background, bg = c.blue },
    OperatorSandwichDelete = { fg = c.background, bg = c.blue },
  }
end
