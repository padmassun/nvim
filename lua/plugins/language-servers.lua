-- Errors, go to definition, rename and type hints. The servers and their keys are in lua/user/language_servers.lua,
-- how errors look in lua/user/diagnostics.lua.

---@type LazySpec
return {
  {
    "neovim/nvim-lspconfig", -- how to start each server
    -- After the start, also for the files that are open by then. Not while a file opens, such as with BufReadPre:
    -- Neovim would then not find out its type, and show it without colors.
    event = "VeryLazy",
    dependencies = { "mason-org/mason.nvim", "saghen/blink.cmp" },
    keys = {
      { "<Leader>ld", function() vim.diagnostic.open_float() end, desc = "Full error message" },
      { "<Leader>lD", function() require("snacks").picker.diagnostics() end, desc = "List of all errors" },
    },
    config = function() require("user.language_servers").setup() end,
  },
  {
    "mason-org/mason.nvim", -- installs the servers
    cmd = { "Mason", "MasonInstall", "MasonLog", "MasonUninstall", "MasonUpdate" },
    opts = { PATH = "skip" }, -- init.lua adds its folder
    config = function(_, opts)
      require("mason").setup(opts)
      if #vim.api.nvim_list_uis() > 0 then require("user.language_servers").install_missing() end
    end,
  },
  {
    "folke/lazydev.nvim", -- Neovim's own functions, for Lua files
    ft = "lua",
    opts = {},
  },
  { "b0o/schemastore.nvim", lazy = true }, -- the formats of files such as package.json
}
