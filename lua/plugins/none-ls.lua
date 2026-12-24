-- Customize None-ls sources

local python_line_length = "100"

---@type LazySpec
return {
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
}
