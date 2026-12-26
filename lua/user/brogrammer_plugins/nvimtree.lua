-- https://github.com/nvim-tree/nvim-tree.lua

return function(c)
  return {
    NvimTreeFolderName = { fg = c.blue },
    NvimTreeFolderIcon = { fg = c.blue },
    NvimTreeNormal = { fg = c.text, bg = c.surface },
    NvimTreeOpenedFolderName = { fg = c.blue },
    NvimTreeEmptyFolderName = { fg = c.blue },
    NvimTreeIndentMarker = { fg = c.border },
    NvimTreeWinSeparator = { fg = c.selected },
    NvimTreeRootFolder = { fg = c.purple, bold = true },
    NvimTreeSymlink = { fg = c.purple },
    NvimTreeStatuslineNc = { fg = c.background, bg = c.surface },
    NvimTreeGitDirty = { fg = c.yellow },
    NvimTreeGitNew = { fg = c.blue },
    NvimTreeGitDeleted = { fg = c.red },
    NvimTreeSpecialFile = { fg = c.orange },
    NvimTreeImageFile = { fg = c.text },
    NvimTreeOpenedFile = { fg = c.purple },

    -- From tokyonight
    NvimTreeNormalNC = { fg = c.text, bg = c.surface },
  }
end
