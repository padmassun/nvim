-- https://github.com/yetone/avante.nvim

return function(c)
  return {
    AvanteTitle = { fg = c.background, bg = c.purple },
    AvanteReversedTitle = { fg = c.purple, bg = "NONE" },
    AvanteSubtitle = { fg = c.background, bg = c.orange },
    AvanteReversedSubtitle = { fg = c.orange, bg = "NONE" },
    AvanteThirdTitle = { fg = c.background, bg = c.blue },
    AvanteReversedThirdTitle = { fg = c.blue, bg = "NONE" },
    AvanteInlineHint = { fg = c.border },
    AvantePopupHint = { fg = c.border },
    AvanteAnnotation = { fg = c.border },
    AvanteSuggestion = { fg = c.border },
    AvanteConflictCurrent = { fg = c.green, bg = c.surface },
    AvanteConflictCurrentLabel = { fg = c.green, bg = c.surface },
    AvanteConflictIncoming = { fg = c.blue, bg = c.surface },
    AvanteConflictIncomingLabel = { fg = c.blue, bg = c.surface },
    AvanteConflictAncestor = { fg = c.blue, bg = c.surface },
    AvanteConflictAncestorLabel = { fg = c.blue, bg = c.surface },
    AvanteToBeDeleted = { fg = c.red, bg = c.surface },
    AvanteSidebarWinSeparator = { link = "WinSeparator" },
    AvantePromptInput = { link = "NormalFloat" },
    AvantePromptInputBorder = { link = "FloatBorder" },
  }
end
