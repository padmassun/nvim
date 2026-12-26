-- https://github.com/airblade/vim-gitgutter

return function(c)
  return {
    GitGutterAdd = { fg = c.green },
    GitGutterChange = { fg = c.yellow },
    GitGutterDelete = { fg = c.red },
    GitGutterAddLineNr = { fg = c.green },
    GitGutterChangeLineNr = { fg = c.yellow },
    GitGutterDeleteLineNr = { fg = c.red },
  }
end
