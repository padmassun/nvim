-- https://github.com/github/copilot.vim

return function(c)
  return {
    CopilotSuggestion = { fg = c.border },
    CopilotAnnotation = { fg = c.blue },
  }
end
