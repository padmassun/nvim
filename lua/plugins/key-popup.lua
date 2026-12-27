-- Shows the possible keys after Space, g, z and others, when you wait a moment.

---@type LazySpec
return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  opts = {
    delay = 400,
    spec = {
      { "<Leader>a", group = "Claude", mode = { "n", "x" } },
      { "<Leader>f", group = "Find" },
      { "<Leader>g", group = "Git" },
      { "<Leader>h", group = "Files: pinned and open" },
      { "<Leader>l", group = "Code", mode = { "n", "x" } },
    },
  },
}
