-- jk or jj leaves insert mode. A plugin, because with a normal key every j would show up late. Not in terminals: there,
-- lua/user/keybinds.lua sets jk where it does no harm.

---@type LazySpec
return {
  "max397574/better-escape.nvim",
  event = "InsertEnter",
  opts = {
    timeout = 300, -- ms to press the second key
    default_mappings = false,
    mappings = { i = { j = { k = "<Esc>", j = "<Esc>" } } },
  },
}
