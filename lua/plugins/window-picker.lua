-- Shows a letter on each window, to choose one by pressing it. The file tree uses it for w, and <Leader>w to go to a
-- window (lua/user/keybinds.lua).

---@type LazySpec
return {
  "s1n7ax/nvim-window-picker",
  name = "window-picker",
  version = "2.*",
  lazy = true,
  opts = {
    hint = "floating-big-letter", -- the default needs a status line for each window
    show_prompt = false,
  },
}
