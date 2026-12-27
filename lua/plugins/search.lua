-- Searchable lists of files and text, from snacks.nvim (lua/plugins/snacks.lua turns them on). Type parts of a name in
-- any order; Enter opens it, Ctrl+V in a split. Alt+I also shows files that Git ignores.

local function pick(source)
  return function() require("snacks").picker[source]() end
end

---@type LazySpec
return {
  "folke/snacks.nvim",
  keys = {
    { "<Leader>ff", pick "smart", desc = "Open a file" },
    { "<Leader>fb", function() require("user.file_list").toggle() end, desc = "Pinned and open files" },
    { "<Leader>fw", pick "grep", desc = "Search text in files" },
  },
  opts = {
    picker = {
      sources = {
        -- Open files first, then recent ones, then all others. Only those in the current folder.
        smart = { title = "Open a file", filter = { cwd = true } },
        -- Files such as .gitignore and .env, but not the .git folder
        files = { hidden = true },
        grep = { title = "Search text", hidden = true },
      },
    },
  },
}
