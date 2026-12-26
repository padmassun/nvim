-- https://github.com/saghen/blink.indent

return function(c)
  return {
    BlinkIndent = { fg = c.selected },
    BlinkIndentScope = { fg = c.dim_text },
    BlinkIndentRed = { fg = c.red },
    BlinkIndentOrange = { fg = c.orange },
    BlinkIndentYellow = { fg = c.yellow },
    BlinkIndentGreen = { fg = c.green },
    BlinkIndentCyan = { fg = c.blue },
    BlinkIndentBlue = { fg = c.blue },
    BlinkIndentViolet = { fg = c.purple },
    BlinkIndentRedUnderline = { sp = c.red, underline = true },
    BlinkIndentOrangeUnderline = { sp = c.orange, underline = true },
    BlinkIndentYellowUnderline = { sp = c.yellow, underline = true },
    BlinkIndentGreenUnderline = { sp = c.green, underline = true },
    BlinkIndentCyanUnderline = { sp = c.blue, underline = true },
    BlinkIndentBlueUnderline = { sp = c.blue, underline = true },
    BlinkIndentVioletUnderline = { sp = c.purple, underline = true },
  }
end
