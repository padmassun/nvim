-- The AstroCommunity pack quits Neovim when the last file window closes and only sidebars such as
-- the file tree remain, which looks like a crash. Stay open instead; quit with :qa.
---@type LazySpec
return {
  "folke/edgy.nvim",
  opts = { exit_when_last = false },
}
