-- Typing (, [, { or a quote adds the closing one, and Enter between two brackets opens a line for the code.
-- <Leader>ua turns it off and on (lua/plugins/switches.lua).

---@type LazySpec
return {
  "windwp/nvim-autopairs",
  event = "InsertEnter",
  opts = {
    check_ts = true, -- looks at the code around it, for example not inside a string
    disable_filetype = { "snacks_picker_input" },
  },
}
