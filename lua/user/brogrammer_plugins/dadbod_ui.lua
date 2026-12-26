-- https://github.com/kristijanhusak/vim-dadbod-ui

return function(c)
  return {
    NotificationInfo = { fg = c.blue, bg = c.surface },
    NotificationWarning = { fg = c.yellow, bg = c.surface },
    NotificationError = { fg = c.red, bg = c.surface },
  }
end
