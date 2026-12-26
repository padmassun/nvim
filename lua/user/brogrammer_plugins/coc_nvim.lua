-- https://github.com/neoclide/coc.nvim

return function(c)
  return {
    CocMenuSel = { link = "PmenuSel" },
    CocPumSearch = { fg = c.blue, bold = true },
    CocInlayHint = { fg = c.border, italic = true },
  }
end
