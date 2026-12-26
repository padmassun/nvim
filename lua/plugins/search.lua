-- Searchable lists of files and text, from snacks.nvim (lua/plugins/snacks.lua turns them on). Type parts of a name in
-- any order; Enter opens it, Ctrl+V in a split. Alt+I also shows files that Git ignores.
-- In the list of open files, Ctrl+X closes one.

local function pick(source)
  return function() require("snacks").picker[source]() end
end

---@type LazySpec
return {
  "folke/snacks.nvim",
  keys = {
    { "<Leader>ff", pick "smart", desc = "Open a file" },
    { "<Leader>fb", pick "buffers", desc = "Open files only" },
    { "<Leader>fw", pick "grep", desc = "Search text in files" },
  },
  opts = {
    picker = {
      sources = {
        -- Open files first, then recent ones, then all others. Only those in the current folder.
        smart = { filter = { cwd = true } },
        -- Files such as .gitignore and .env, but not the .git folder
        files = { hidden = true },
        grep = { hidden = true },
      },
    },
  },
}
