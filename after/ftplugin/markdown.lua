-- Not in lua/user/keybinds.lua, because it is only for Markdown files

vim.keymap.set(
  "n",
  "<Leader>m",
  function() require("user.markdown_page").open() end,
  { buffer = true, desc = "Edit [M]arkdown as a page in the browser" }
)
