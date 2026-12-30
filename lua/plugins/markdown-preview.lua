-- Shows a Markdown file in the browser as a page that looks like a Word document, and follows what you type. It only
-- shows the file and never changes it. :MarkdownPreviewStop ends it, and so does closing Neovim.
-- The look of the page is in markdown/word.css.

---@type LazySpec
return {
  "iamcco/markdown-preview.nvim",
  ft = "markdown",
  -- Downloads a program that needs no Node.js. Not a function, as its README says: lazy.nvim does not load the plugin
  -- before it runs one.
  build = ":call mkdp#util#install_sync()",
  keys = {
    { "<Leader>m", "<Cmd>MarkdownPreview<CR>", ft = "markdown", desc = "Show [M]arkdown as a page in the browser" },
  },
  init = function()
    vim.g.mkdp_auto_close = 0 -- the page stays when you go to another file
    vim.g.mkdp_theme = "light" -- white paper, also when Windows is dark
    vim.g.mkdp_page_title = "${name}"
    vim.g.mkdp_markdown_css = vim.fn.stdpath "config" .. "/markdown/word.css"
  end,
}
