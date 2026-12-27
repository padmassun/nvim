-- Treesitter reads the structure of the code, for better colors and for folding.

-- Installed at the first start. Others: :TSInstall <language>
-- stylua: ignore
local languages = {
  "python", "html", "htmldjango", "css", "scss", "javascript", "jsdoc", "typescript", "tsx", "json", "yaml", "toml",
  "c", "cpp", "bash", "lua", "vim", "vimdoc", "query", "regex", "markdown", "markdown_inline", "diff",
  "comment",
}

---@type LazySpec
return {
  "nvim-treesitter/nvim-treesitter",
  branch = "main",
  lazy = false,
  build = ":TSUpdate",
  config = function()
    require("user.large_files").setup()
    local treesitter = require "nvim-treesitter"
    -- Not the usual folder, which the `astrovim` branch uses
    treesitter.setup { install_dir = vim.fn.stdpath "data" .. "/treesitter-own" }
    local group = vim.api.nvim_create_augroup("user_treesitter", { clear = true })

    -- Building them needs this program, which Mason installs at the first start (lua/user/language_servers.lua)
    if vim.fn.executable "tree-sitter" == 1 then
      treesitter.install(languages)
    else
      vim.api.nvim_create_autocmd("User", {
        group = group,
        pattern = "ToolInstalled:tree-sitter",
        callback = function() treesitter.install(languages) end,
      })
    end

    vim.api.nvim_create_autocmd("FileType", {
      group = group,
      desc = "Color code with treesitter where its language is installed",
      callback = function(event) pcall(vim.treesitter.start, event.buf) end,
    })
  end,
}
