-- Customize None-ls sources

local python_line_length = "100"

-- Only corrects the indentation of Django templates; it never moves tags or line breaks.
-- Mason does not have it, see README.md for the installation.
local djhtml_command = vim.fn.expand(
  vim.fn.has "win32" == 1 and "~/.local/opt/djhtml/Scripts/djhtml.exe" or "~/.local/opt/djhtml/bin/djhtml"
)

---@type LazySpec
return {
  {
    "nvimtools/none-ls.nvim",
    opts = function(_, opts)
      if vim.fn.executable(djhtml_command) == 0 then return end
      opts.sources = opts.sources or {}
      table.insert(
        opts.sources,
        require("null-ls").builtins.formatting.djhtml.with { command = djhtml_command, filetypes = { "htmldjango" } }
      )
    end,
  },
  {
    -- mason-null-ls registers every Mason-installed tool automatically; these handlers
    -- replace that for black and isort so each runs once with our arguments
    "jay-babu/mason-null-ls.nvim",
    opts = {
      handlers = {
        black = function()
          local null_ls = require "null-ls"
          null_ls.register(null_ls.builtins.formatting.black.with {
            extra_args = { "--line-length", python_line_length },
          })
        end,
        isort = function()
          local null_ls = require "null-ls"
          null_ls.register(null_ls.builtins.formatting.isort.with {
            extra_args = { "--profile", "black", "--line-length", python_line_length },
          })
        end,
      },
    },
  },
}
