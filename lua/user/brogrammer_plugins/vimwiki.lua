-- https://github.com/vimwiki/vimwiki

return function(c)
  return {
    VimwikiLink = { fg = c.blue, bg = "NONE" },
    VimwikiHeaderChar = { fg = c.border, bg = "NONE" },
    VimwikiHR = { fg = c.yellow, bg = "NONE" },
    VimwikiList = { fg = c.orange, bg = "NONE" },
    VimwikiTag = { fg = c.orange, bg = "NONE" },
    VimwikiMarkers = { fg = c.dim_text, bg = "NONE" },
    VimwikiHeader1 = { fg = c.orange, bg = "NONE", bold = true },
    VimwikiHeader2 = { fg = c.green, bg = "NONE", bold = true },
    VimwikiHeader3 = { fg = c.blue, bg = "NONE", bold = true },
    VimwikiHeader4 = { fg = c.blue, bg = "NONE", bold = true },
    VimwikiHeader5 = { fg = c.yellow, bg = "NONE", bold = true },
    VimwikiHeader6 = { fg = c.purple, bg = "NONE", bold = true },

    -- From tokyonight
    VimwikiHeader7 = { fg = c.orange, bg = "NONE", bold = true },
    VimwikiHeader8 = { fg = c.red, bg = "NONE", bold = true },
  }
end
