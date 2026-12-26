-- https://github.com/petertriho/nvim-scrollbar
-- From tokyonight

return function(c)
  return {
    ScrollbarError = { fg = c.red, bg = "NONE" },
    ScrollbarErrorHandle = { fg = c.red, bg = c.selected },
    ScrollbarHandle = { fg = "NONE", bg = c.selected },
    ScrollbarHint = { fg = c.blue, bg = "NONE" },
    ScrollbarHintHandle = { fg = c.blue, bg = c.selected },
    ScrollbarInfo = { fg = c.blue, bg = "NONE" },
    ScrollbarInfoHandle = { fg = c.blue, bg = c.selected },
    ScrollbarMisc = { fg = c.purple, bg = "NONE" },
    ScrollbarMiscHandle = { fg = c.purple, bg = c.selected },
    ScrollbarSearch = { fg = c.orange, bg = "NONE" },
    ScrollbarSearchHandle = { fg = c.orange, bg = c.selected },
    ScrollbarWarn = { fg = c.yellow, bg = "NONE" },
    ScrollbarWarnHandle = { fg = c.yellow, bg = c.selected },
  }
end
