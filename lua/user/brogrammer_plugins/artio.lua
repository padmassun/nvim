-- https://github.com/comfysage/artio.nvim

return function(c)
  return {
    ArtioNormal = { fg = c.text, bg = c.surface },
    ArtioSel = { fg = c.orange, bg = c.selected, bold = true },
    ArtioMatch = { fg = c.blue },
    ArtioPointer = { fg = c.orange },
    ArtioPrompt = { fg = c.blue },
    ArtioMark = { fg = c.yellow },
    ArtioMarkLine = { link = "Visual" },
  }
end
