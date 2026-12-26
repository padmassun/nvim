-- https://github.com/mfussenegger/nvim-dap

return function(c)
  return {
    DapBreakpoint = { fg = c.red },
    DapBreakpointCondition = { fg = c.yellow },
    DapBreakpointRejected = { fg = c.purple },
    DapLogPoint = { fg = c.blue },
    DapStopped = { fg = c.orange },
    DapStoppedLine = { bg = c.changed },
  }
end
