-- https://github.com/ibhagwan/fzf-lua

return function(c)
  return {
    FzfLuaNormal = { link = "NormalFloat" },
    FzfLuaBorder = { link = "FloatBorder" },
    FzfLuaTitle = { link = "FloatTitle" },
    FzfLuaHeaderBind = { fg = c.yellow },
    FzfLuaHeaderText = { fg = c.orange },
    FzfLuaDirPart = { link = "NonText" },
    FzfLuaFzfMatch = { fg = c.blue },
    FzfLuaFzfPrompt = { fg = c.blue },
    FzfLuaPathColNr = { fg = c.blue },
    FzfLuaPathLineNr = { fg = c.green },
    FzfLuaBufName = { fg = c.purple },
    FzfLuaBufNr = { fg = c.yellow },
    FzfLuaBufFlagCur = { fg = c.orange },
    FzfLuaBufFlagAlt = { fg = c.blue },
    FzfLuaTabTitle = { fg = c.blue },
    FzfLuaTabMarker = { fg = c.yellow },
    FzfLuaLiveSym = { fg = c.orange },

    -- From tokyonight
    FzfLuaCursor = { link = "IncSearch" },
    FzfLuaFilePart = { link = "FzfLuaFzfNormal" },
    FzfLuaFzfCursorLine = { link = "Visual" },
    FzfLuaFzfNormal = { fg = c.text },
    FzfLuaFzfPointer = { fg = c.red },
    FzfLuaFzfSeparator = { fg = c.orange, bg = c.surface },
    FzfLuaPath = { link = "Directory" },
    FzfLuaPreviewTitle = { fg = c.border, bg = c.surface },
  }
end
