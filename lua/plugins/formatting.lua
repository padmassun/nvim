-- Formats the file or the selection with a key, never on save. Mason installs the tools (lua/user/language_servers.lua),
-- except djhtml, see README.md. :ConformInfo shows what went wrong.

local python_line_length = "100"
local djhtml = vim.fn.has "win32" == 1 and "~/.local/opt/djhtml/Scripts/djhtml.exe" or "~/.local/opt/djhtml/bin/djhtml"

local function format() require("conform").format { async = true } end

---@type LazySpec
return {
  "stevearc/conform.nvim",
  cmd = "ConformInfo",
  keys = {
    { "<Leader>lf", format, mode = { "n", "x" }, desc = "Format file or selection" },
    -- Many terminals, such as GNOME Terminal, send this as <Tab>
    { "<C-S-i>", format, mode = { "n", "x" }, desc = "Format file or selection" },
  },
  opts = {
    formatters_by_ft = {
      css = { "prettier" },
      html = { "prettier" },
      htmldjango = { "djhtml" }, -- only corrects the indentation
      javascript = { "prettier" },
      javascriptreact = { "prettier" },
      json = { "prettier" },
      jsonc = { "prettier" },
      lua = { "stylua" },
      python = { "isort", "black" },
      scss = { "prettier" },
      typescript = { "prettier" },
      typescriptreact = { "prettier" },
    },
    formatters = {
      black = { prepend_args = { "--line-length", python_line_length } },
      djhtml = { command = vim.fn.expand(djhtml), args = { "-" } },
      isort = { prepend_args = { "--profile", "black", "--line-length", python_line_length } },
      -- For a selection, their own option misses lines, so let conform.nvim pick the changes
      prettier = { range_args = false },
      stylua = { range_args = false },
    },
  },
  config = function(_, opts)
    require("conform").setup(opts)
    require("user.keep_folds").setup_formatting()
  end,
}
