-- Pins the few files that you work in most, for each project folder, and jumps to them with one key.
-- lua/user/file_list.lua shows them together with the other open files.

local function pin_file()
  if require("user.file_list").pin(vim.api.nvim_get_current_buf()) then
    local name = vim.fn.expand "%:t"
    vim.notify("Pinned " .. name)
  end
end

local keys = {
  { "<Leader>ha", pin_file, desc = "Pin this file" },
  { "<Leader>hh", function() require("user.file_list").toggle() end, desc = "Show pinned and open files" },
}
for number = 1, 4 do
  table.insert(keys, {
    "<Leader>" .. number,
    function() require("user.file_list").open_pin(number) end,
    desc = "Pinned file " .. number,
  })
end

---@type LazySpec
return {
  "ThePrimeagen/harpoon",
  branch = "harpoon2",
  dependencies = { "nvim-lua/plenary.nvim" },
  keys = keys,
  config = function() require("harpoon"):setup() end,
}
