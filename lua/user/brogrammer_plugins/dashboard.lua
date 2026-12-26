-- https://github.com/nvimdev/dashboard-nvim

return function(c)
  return {
    DashboardShortCut = { fg = c.purple },
    DashboardHeader = { fg = c.blue },
    DashboardCenter = { fg = c.green },
    DashboardFooter = { fg = c.yellow, italic = true },
    DashboardMruTitle = { fg = c.blue },
    DashboardProjectTitle = { fg = c.blue },
    DashboardFiles = { fg = c.purple },
    DashboardKey = { fg = c.orange },
    DashboardDesc = { fg = c.blue },
    DashboardIcon = { fg = c.purple, bold = true },

    -- From tokyonight
    DashboardMruIcon = { fg = c.purple },
    DashboardProjectIcon = { fg = c.yellow },
    DashboardProjectTitleIcon = { fg = c.orange },
    DashboardShortCutIcon = { fg = c.purple },
  }
end
