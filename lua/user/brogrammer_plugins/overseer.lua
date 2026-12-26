-- https://github.com/stevearc/overseer.nvim

return function(c)
  return {
    OverseerPENDING = { fg = c.border },
    OverseerRUNNING = { fg = c.yellow },
    OverseerSUCCESS = { fg = c.green },
    OverseerCANCELED = { fg = c.dim_text },
    OverseerFAILURE = { fg = c.red },
    OverseerTask = { fg = c.blue },
    OverseerTaskBorder = { fg = c.blue },
    OverseerOutput = { fg = c.text },
    OverseerComponent = { fg = c.yellow },
    OverseerField = { fg = c.green },
  }
end
