-- https://github.com/mhinz/vim-signify

return function(c)
  return {
    SignifySignAdd = { fg = c.green },
    SignifySignChange = { fg = c.yellow },
    SignifySignDelete = { fg = c.red },
  }
end
