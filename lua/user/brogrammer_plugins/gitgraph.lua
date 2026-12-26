-- https://github.com/isakbm/gitgraph.nvim

return function(c)
  return {
    GitGraphHash = { fg = c.purple },
    GitGraphTimestamp = { fg = c.purple },
    GitGraphAuthor = { fg = c.orange },
    GitGraphBranchName = { fg = c.blue },
    GitGraphBranchTag = { fg = c.purple },
    GitGraphBranchMsg = { fg = c.dim_text },
    GitGraphBranch1 = { fg = c.yellow },
    GitGraphBranch2 = { fg = c.purple },
    GitGraphBranch3 = { fg = c.blue },
    GitGraphBranch4 = { fg = c.green },
    GitGraphBranch5 = { fg = c.red },
  }
end
