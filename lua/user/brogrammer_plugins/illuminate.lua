-- https://github.com/RRethy/vim-illuminate

return function(c)
  return {
    IlluminatedWordText = { bg = c.selected },
    IlluminatedWordRead = { bg = c.selected },
    IlluminatedWordWrite = { bg = c.selected },

    -- From tokyonight
    illuminatedCurWord = { bg = c.selected },
    illuminatedWord = { bg = c.selected },
  }
end
