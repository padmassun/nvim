-- https://github.com/SmiteshP/nvim-navic

return function(c)
  return {
    NavicIconsFile = { fg = c.blue, bg = "NONE" },
    NavicIconsModule = { fg = c.blue, bg = "NONE" },
    NavicIconsNamespace = { fg = c.blue, bg = "NONE" },
    NavicIconsPackage = { fg = c.blue, bg = "NONE" },
    NavicIconsClass = { fg = c.yellow, bg = "NONE" },
    NavicIconsMethod = { fg = c.blue, bg = "NONE" },
    NavicIconsProperty = { fg = c.green, bg = "NONE" },
    NavicIconsField = { fg = c.green, bg = "NONE" },
    NavicIconsConstructor = { fg = c.blue, bg = "NONE" },
    NavicIconsEnum = { fg = c.green, bg = "NONE" },
    NavicIconsInterface = { fg = c.yellow, bg = "NONE" },
    NavicIconsFunction = { fg = c.blue, bg = "NONE" },
    NavicIconsVariable = { fg = c.orange, bg = "NONE" },
    NavicIconsConstant = { fg = c.orange, bg = "NONE" },
    NavicIconsString = { fg = c.green, bg = "NONE" },
    NavicIconsNumber = { fg = c.orange, bg = "NONE" },
    NavicIconsBoolean = { fg = c.orange, bg = "NONE" },
    NavicIconsArray = { fg = c.orange, bg = "NONE" },
    NavicIconsObject = { fg = c.orange, bg = "NONE" },
    NavicIconsKey = { fg = c.purple, bg = "NONE" },
    NavicIconsNull = { fg = c.orange, bg = "NONE" },
    NavicIconsEnumMember = { fg = c.red, bg = "NONE" },
    NavicIconsStruct = { fg = c.blue, bg = "NONE" },
    NavicIconsEvent = { fg = c.blue, bg = "NONE" },
    NavicIconsOperator = { fg = c.blue, bg = "NONE" },
    NavicIconsTypeParameter = { fg = c.blue, bg = "NONE" },
    NavicText = { fg = c.blue, bg = "NONE" },
    NavicSeparator = { fg = c.text, bg = "NONE" },

    -- From tokyonight
    NavicIconsColor = { link = "LspKindColor" },
    NavicIconsFolder = { link = "LspKindFolder" },
    NavicIconsKeyword = { link = "LspKindKeyword" },
    NavicIconsReference = { link = "LspKindReference" },
    NavicIconsSnippet = { link = "LspKindSnippet" },
    NavicIconsText = { link = "LspKindText" },
    NavicIconsUnit = { link = "LspKindUnit" },
    NavicIconsValue = { link = "LspKindValue" },
  }
end
