-- The file tree on the left. Press ? in it to see its own keys.

local window_before_tree

local function is_file_window(window)
  if not window or not vim.api.nvim_win_is_valid(window) then return false end
  if vim.api.nvim_win_get_tabpage(window) ~= vim.api.nvim_get_current_tabpage() then return false end
  local buffer = vim.api.nvim_win_get_buf(window)
  return vim.bo[buffer].buftype == "" and vim.api.nvim_win_get_config(window).relative == ""
end

-- Switches between the tree, which opens if needed, and the file window that you came from
local function toggle_focus()
  if vim.bo.filetype ~= "neo-tree" then
    window_before_tree = vim.api.nvim_get_current_win()
    vim.cmd.Neotree "focus"
    return
  end
  local windows = { window_before_tree }
  vim.list_extend(windows, vim.api.nvim_tabpage_list_wins(0))
  for _, window in pairs(windows) do
    if is_file_window(window) then return vim.api.nvim_set_current_win(window) end
  end
end

---@type LazySpec
return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    lazy = false, -- it loads most of itself later, and also opens folders: nvim .
    dependencies = { "nvim-lua/plenary.nvim", "MunifTanjim/nui.nvim", "nvim-mini/mini.icons" },
    init = function() vim.g.loaded_netrwPlugin = 1 end, -- Neovim's own file explorer
    keys = {
      { "<Leader>e", "<Cmd>Neotree toggle<CR>", desc = "Show / hide file tree" },
      { "<Leader>o", toggle_focus, desc = "Switch between file tree and file" },
    },
    opts = {
      popup_border_style = "", -- the one from 'winborder'
      window = {
        width = 30,
        mappings = { ["<space>"] = "none" }, -- so that the Space keys work in the tree too
      },
      default_component_configs = { indent = { padding = 0 } },
      filesystem = {
        follow_current_file = { enabled = true },
        hijack_netrw_behavior = "open_current",
        use_libuv_file_watcher = vim.fn.has "win32" ~= 1, -- show new files at once
      },
      event_handlers = {
        {
          event = "neo_tree_buffer_enter",
          handler = function()
            vim.opt_local.signcolumn = "auto"
            vim.opt_local.foldcolumn = "0"
          end,
        },
      },
    },
  },
  {
    -- File icons. Other plugins ask nvim-web-devicons for them, which this stands in for.
    "nvim-mini/mini.icons",
    lazy = true,
    opts = {},
    init = function()
      package.preload["nvim-web-devicons"] = function()
        require("mini.icons").mock_nvim_web_devicons()
        return package.loaded["nvim-web-devicons"]
      end
    end,
  },
}
