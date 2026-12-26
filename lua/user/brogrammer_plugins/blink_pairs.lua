-- https://github.com/saghen/blink.pairs

return function(c)
  return {
    BlinkPairsRed = { fg = c.red },
    BlinkPairsYellow = { fg = c.yellow },
    BlinkPairsBlue = { fg = c.blue },
    BlinkPairsOrange = { fg = c.orange },
    BlinkPairsGreen = { fg = c.green },
    BlinkPairsPurple = { fg = c.purple },
    BlinkPairsCyan = { fg = c.blue },
    BlinkPairsUnmatched = { fg = c.red },
    BlinkPairsMatchParen = { link = "MatchParen" },
  }
end
