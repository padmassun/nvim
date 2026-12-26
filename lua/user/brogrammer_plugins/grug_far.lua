-- https://github.com/MagicDuck/grug-far.nvim

return function(c)
  return {
    GrugFarResultsMatch = { link = "IncSearch" },

    -- From tokyonight
    GrugFarHelpHeader = { fg = c.border },
    GrugFarHelpHeaderKey = { fg = c.blue },
    GrugFarInputLabel = { fg = c.blue },
    GrugFarInputPlaceholder = { fg = c.border },
    GrugFarResultsChangeIndicator = { fg = c.purple },
    GrugFarResultsHeader = { fg = c.orange },
    GrugFarResultsLineColumn = { fg = c.border },
    GrugFarResultsLineNo = { fg = c.border },
    GrugFarResultsStats = { fg = c.blue },
  }
end
