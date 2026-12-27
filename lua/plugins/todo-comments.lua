-- Comments that start with a word such as TODO:, FIXME: or NOTE: get a color, and a list. The list needs ripgrep.

---@type LazySpec
return {
  "folke/todo-comments.nvim",
  event = { "BufReadPost", "BufNewFile" },
  dependencies = { "nvim-lua/plenary.nvim", "folke/snacks.nvim" },
  keys = {
    { "]T", function() require("todo-comments").jump_next() end, desc = "Next TODO comment" },
    { "[T", function() require("todo-comments").jump_prev() end, desc = "Previous TODO comment" },
    {
      "<Leader>fT",
      function() require("snacks").picker.todo_comments { title = "TODO comments" } end,
      desc = "[T]ODO comments",
    },
  },
  opts = { signs = false }, -- they would hide the Git bars
}
