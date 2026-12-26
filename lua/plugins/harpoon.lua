-- Pins the few files that you work in most, for each project folder, and jumps to them with one key.
-- In the list, delete or move lines to unpin or reorder files. Closing it saves that.

local function list() return require("harpoon"):list() end

local function pin_file()
  if vim.bo.buftype ~= "" or vim.api.nvim_buf_get_name(0) == "" then
    vim.notify("There is no file here to pin", vim.log.levels.WARN)
    return
  end
  list():add()
  local name = vim.fn.expand "%:t"
  vim.notify("Pinned " .. name)
end

local keys = {
  { "<Leader>ha", pin_file, desc = "Pin this file" },
  {
    "<Leader>hh",
    function() require("harpoon").ui:toggle_quick_menu(list(), { title = " Pinned files " }) end,
    desc = "Show pinned files",
  },
}
for number = 1, 4 do
  table.insert(keys, {
    "<Leader>" .. number,
    function()
      if list():get(number) then
        list():select(number)
      else
        vim.notify("Nothing is pinned as number " .. number)
      end
    end,
    desc = "Pinned file " .. number,
  })
end

---@type LazySpec
return {
  "ThePrimeagen/harpoon",
  branch = "harpoon2",
  dependencies = { "nvim-lua/plenary.nvim" },
  keys = keys,
  config = function()
    local harpoon = require "harpoon"
    harpoon:setup { settings = { save_on_toggle = true, sync_on_ui_close = true } }
    harpoon:extend(require("harpoon.extensions").builtins.highlight_current_file())
  end,
}
