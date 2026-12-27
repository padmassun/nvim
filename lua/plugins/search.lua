-- Searchable lists of files and text, from snacks.nvim (lua/plugins/snacks.lua turns them on). Type parts of a name in
-- any order; Enter opens it, Ctrl+V in a split. Alt+I also shows files that Git ignores.

local function pick(source)
  return function() require("snacks").picker[source]() end
end

-- The functions and classes of this file: from the language server, else from the structure of the code
local function pick_symbol()
  local has_server = #vim.lsp.get_clients { bufnr = 0, method = "textDocument/documentSymbol" } > 0
  require("snacks").picker[has_server and "lsp_symbols" or "treesitter"]()
end

-- From any folder, unlike the other lists
local function pick_config_file()
  require("snacks").picker.files { title = "Open a file of this config", cwd = vim.fn.stdpath "config" }
end

---@type LazySpec
return {
  "folke/snacks.nvim",
  keys = {
    { "<Leader>ff", pick "smart", desc = "Open a file" },
    { "<Leader>fa", pick_config_file, desc = "Open a file of this config" },
    { "<Leader>fb", function() require("user.file_list").toggle() end, desc = "Pinned and open files" },
    { "<Leader>fw", pick "grep", desc = "Search text in files" },
    { "<Leader>f<CR>", pick "resume", desc = "Last search again" },
    { "<Leader>fc", pick "grep_word", mode = { "n", "x" }, desc = "Word under [c]ursor, or selection" },
    { "<Leader>fh", pick "help", desc = "[H]elp" },
    { "<Leader>fk", pick "keymaps", desc = "[K]eys" },
    { "<Leader>fu", pick "undo", desc = "[U]ndo history" },
    { "<Leader>ls", pick_symbol, desc = "[S]ymbols in this file" },
  },
  opts = {
    picker = {
      sources = {
        -- Open files first, then recent ones, then all others. Only those in the current folder.
        smart = { title = "Open a file", filter = { cwd = true } },
        -- Files such as .gitignore and .env, but not the .git folder
        files = { hidden = true },
        grep = { title = "Search text", hidden = true },
        grep_word = { hidden = true },
      },
    },
  },
}
