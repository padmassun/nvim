-- Shows Markdown files as rendered text: headings, tables, lists and code blocks. Insert and visual mode show the plain
-- text. <Leader>um (switches.lua) turns it off and on. The colors are in lua/user/brogrammer_plugins/render_markdown.lua.

---@type LazySpec
return {
  "MeanderingProgrammer/render-markdown.nvim",
  ft = "markdown",
  dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-mini/mini.icons" },
  opts = {
    sign = { enabled = false }, -- they would hide the Git bars
    -- Normal mode also shows the line with the cursor rendered. It needs both: the first is for what the plugin draws,
    -- the second for the characters that Neovim hides.
    max_file_size = require("user.large_files").LARGEST_MARKDOWN_MB,
    anti_conceal = { enabled = false },
    win_options = { concealcursor = { rendered = "nc" } },
    -- In a Claude diff, a changed table row stays plain text, so that you see what changed
    custom_handlers = {
      markdown = {
        parse = function(context)
          local drawn = require("render-markdown.handler.markdown").parse(context)
          return require("user.claude_inline_view").without_changed_rows(context.buf, drawn)
        end,
      },
    },
  },
}
