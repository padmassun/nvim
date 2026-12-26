-- https://github.com/nvim-neotest/neotest

return function(c)
  return {
    NeotestPassed = { fg = c.green },
    NeotestFailed = { fg = c.red },
    NeotestRunning = { fg = c.yellow },
    NeotestSkipped = { fg = c.blue },
    NeotestTest = { fg = c.text },
    NeotestNamespace = { fg = c.purple },
    NeotestFocused = { bold = true, underline = true },
    NeotestFile = { fg = c.blue },
    NeotestDir = { fg = c.blue },
    NeotestIndent = { fg = c.border },
    NeotestExpandMarker = { fg = c.border },
    NeotestAdapterName = { fg = c.orange },
    NeotestWinSelect = { fg = c.blue, bold = true },
    NeotestMarked = { fg = c.orange, bold = true },
    NeotestTarget = { fg = c.red },
    NeotestUnknown = { fg = c.text },

    -- From tokyonight
    NeotestBorder = { fg = c.blue },
  }
end
