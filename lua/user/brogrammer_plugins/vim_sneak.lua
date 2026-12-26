-- https://github.com/justinmk/vim-sneak

return function(c)
  return {
    Sneak = { fg = c.background, bg = c.purple },
    SneakScope = { bg = c.text },
  }
end
