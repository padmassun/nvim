-- Suggestions while you type, from the language server, file paths and the words in the file. Tab or Enter accepts
-- the selected one, Ctrl+E closes the list.

---@type LazySpec
return {
  "saghen/blink.cmp",
  version = "1.*", -- a release, which comes with the ready-made search part
  event = "InsertEnter",
  ---@module "blink.cmp"
  ---@type blink.cmp.Config
  opts = {
    keymap = {
      preset = "none",
      ["<Tab>"] = { "select_and_accept", "snippet_forward", "fallback" },
      ["<S-Tab>"] = { "snippet_backward", "fallback" },
      ["<CR>"] = { "accept", "fallback" },
      ["<Down>"] = { "select_next", "fallback" },
      ["<Up>"] = { "select_prev", "fallback" },
      ["<C-n>"] = { "select_next", "fallback_to_mappings" },
      ["<C-p>"] = { "select_prev", "fallback_to_mappings" },
      ["<C-Space>"] = { "show", "show_documentation", "hide_documentation" },
      ["<C-e>"] = { "cancel", "fallback" },
    },
    sources = { default = { "lsp", "path", "buffer" } },
    cmdline = { enabled = false },
    completion = {
      list = { selection = { preselect = true, auto_insert = false } },
      documentation = { auto_show = true, auto_show_delay_ms = 200 },
      menu = {
        draw = {
          components = {
            kind_icon = {
              text = function(ctx)
                local category = ctx.source_name == "Path" and (ctx.kind == "Folder" and "directory" or "file") or "lsp"
                local name = category == "lsp" and ctx.kind or ctx.label
                return require("mini.icons").get(category, name) .. ctx.icon_gap
              end,
            },
          },
        },
      },
    },
  },
}
