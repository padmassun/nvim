-- https://github.com/rcarriga/nvim-notify

return function(c)
  return {
    NotifyBackground = { bg = c.surface },
    NotifyERRORBorder = { fg = c.red },
    NotifyERRORIcon = { fg = c.red },
    NotifyERRORTitle = { fg = c.red, italic = true },
    NotifyWARNBorder = { fg = c.yellow },
    NotifyWARNIcon = { fg = c.yellow },
    NotifyWARNTitle = { fg = c.yellow, italic = true },
    NotifyINFOBorder = { fg = c.blue },
    NotifyINFOIcon = { fg = c.blue },
    NotifyINFOTitle = { fg = c.blue, italic = true },
    NotifyDEBUGBorder = { fg = c.orange },
    NotifyDEBUGIcon = { fg = c.orange },
    NotifyDEBUGTitle = { fg = c.orange, italic = true },
    NotifyTRACEBorder = { fg = c.text },
    NotifyTRACEIcon = { fg = c.text },
    NotifyTRACETitle = { fg = c.text, italic = true },

    -- From tokyonight
    NotifyDEBUGBody = { fg = c.text, bg = c.surface },
    NotifyERRORBody = { fg = c.text, bg = c.surface },
    NotifyINFOBody = { fg = c.text, bg = c.surface },
    NotifyTRACEBody = { fg = c.text, bg = c.surface },
    NotifyWARNBody = { fg = c.text, bg = c.surface },
  }
end
