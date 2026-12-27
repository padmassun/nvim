-- Shows the possible keys after Space, g, z and others, when you wait a moment.

local scroll_up = { ["<C-U>"] = true, ["<ScrollWheelUp>"] = true }
local scroll_down = { ["<C-D>"] = true, ["<ScrollWheelDown>"] = true }

-- which-key itself scrolls only with Ctrl+D and Ctrl+U, and not where these are keys of their own, as in ]<C-d>. The
-- mouse wheel would close the popup. So while there is more to see, all of them scroll.
-- These are private functions of which-key: if an update removes them, its own scrolling remains.
local function improve_scrolling()
  local has_state, state = pcall(require, "which-key.state")
  local has_view, view = pcall(require, "which-key.view")
  if not (has_state and has_view and state.check and view.scroll and view.valid) then return end
  local check = state.check
  state.check = function(current, key, ...)
    if key and (scroll_up[key] or scroll_down[key]) and view.valid() then
      local popup = view.view
      local has_more = vim.api.nvim_buf_line_count(popup.buf) > vim.api.nvim_win_get_height(popup.win)
      if has_more then view.scroll(scroll_up[key] == true) end
      if has_more or key:find "Wheel" then return current.node end -- the popup stays open
    end
    return check(current, key, ...)
  end
end

---@type LazySpec
return {
  "folke/which-key.nvim",
  event = "VeryLazy",
  opts = {
    delay = 400,
    win = {
      height = { max = 10 }, -- lines of keys; the line with the help comes below them
      padding = { 0, 2 }, -- no empty lines, which would scroll away
    },
    spec = {
      { "<Leader>a", group = "[A]I: Claude", mode = { "n", "x" } },
      { "<Leader>f", group = "[F]ind", mode = { "n", "x" } },
      { "<Leader>g", group = "[G]it" },
      { "<Leader>h", group = "[H]arpoon: pinned and open files" },
      { "<Leader>l", group = "[L]anguage: code", mode = { "n", "x" } },
      { "<Leader>t", group = "[T]erminal" },
      { "<Leader>u", group = "[U]I: switches" },
      require("user.key_descriptions").spec(), -- for Neovim's own keys
    },
  },
  config = function(_, opts)
    require("which-key").setup(opts)
    improve_scrolling()
  end,
}
