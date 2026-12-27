-- Typing <div> adds </div>, and changing one tag changes its partner. In HTML, Django templates and JSX.

---@type LazySpec
return {
  "windwp/nvim-ts-autotag",
  event = { "BufReadPre", "BufNewFile" },
  opts = {},
}
