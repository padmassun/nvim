-- Shows the possible keys after Space, g, z and others, when you wait a moment.

---@type LazySpec
return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  opts = {
    delay = 400,
    spec = {
      { "<Leader>a", group = "Claude", mode = { "n", "x" } },
      { "<Leader>g", group = "Git" },
    },
  },
}
