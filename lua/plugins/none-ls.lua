-- if true then return {} end -- WARN: REMOVE THIS LINE TO ACTIVATE THIS FILE

-- Customize None-ls sources

---@type LazySpec
return {
  "nvimtools/none-ls.nvim",
  opts = function(_, opts)
    local null_ls = require("null-ls")
    
    opts.sources = opts.sources or {}
    
    vim.list_extend(opts.sources, {
      -- Inject extra arguments to enforce the black profile and 88-char line length
      null_ls.builtins.formatting.isort.with({
        extra_args = { "--profile", "black", "--line-length", "119" },
      }),
      null_ls.builtins.formatting.black.with({
        extra_args = {"--line-length", "119" },
      }),
    })
  end,
}
