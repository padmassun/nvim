-- The file tree on the left. Press ? in it to see its own keys.

local TREE_WIDTH = 30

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

-- After you quit the last file window of a tab page, the tree should not stay there alone. neo-tree's own
-- close_if_last_window can also close other tab pages: it quits again for each window that closes, also for the
-- invisible ones of the cursor animation.
local function leave_with_last_file()
  for _, window in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local is_floating = vim.api.nvim_win_get_config(window).relative ~= ""
    if not is_floating and vim.bo[vim.api.nvim_win_get_buf(window)].filetype ~= "neo-tree" then return end
  end
  if #vim.api.nvim_list_tabpages() > 1 then
    vim.cmd.tabclose()
    return
  end
  -- Show a file with unsaved changes next to the tree before the question about it. After Cancel you are in it.
  for _, file in ipairs(require("user.file_list").open_files()) do
    if file.changed == 1 then
      local tree_window = vim.api.nvim_get_current_win()
      vim.cmd("rightbelow vertical sbuffer " .. file.bufnr)
      vim.api.nvim_win_set_width(tree_window, TREE_WIDTH)
      vim.cmd.redraw()
      break
    end
  end
  vim.cmd "confirm quitall"
end

local function set_up_leaving()
  local group = vim.api.nvim_create_augroup("user_file_tree", { clear = true })
  local quit_window
  vim.api.nvim_create_autocmd("QuitPre", {
    group = group,
    callback = function()
      local window = vim.api.nvim_get_current_win()
      if vim.api.nvim_win_get_config(window).relative == "" then quit_window = window end
    end,
  })
  vim.api.nvim_create_autocmd("WinClosed", {
    group = group,
    callback = function(event)
      if tonumber(event.match) ~= quit_window then return end
      quit_window = nil
      vim.schedule(leave_with_last_file)
    end,
  })
end

---@type LazySpec
return {
  {
    "nvim-neo-tree/neo-tree.nvim",
    branch = "v3.x",
    lazy = false, -- it loads most of itself later, and also opens folders: nvim .
    dependencies = { "nvim-lua/plenary.nvim", "MunifTanjim/nui.nvim", "nvim-mini/mini.icons" },
    init = function()
      vim.g.loaded_netrwPlugin = 1 -- Neovim's own file explorer
      set_up_leaving()
    end,
    keys = {
      { "<Leader>e", "<Cmd>Neotree toggle<CR>", desc = "Show / hide file tree" },
      { "<Leader>o", toggle_focus, desc = "Switch between file tree and file" },
    },
    opts = {
      popup_border_style = "", -- the one from 'winborder'
      window = {
        width = TREE_WIDTH,
        mappings = { ["<space>"] = "none" }, -- so that the Space keys work in the tree too
      },
      default_component_configs = { indent = { padding = 0 } },
      filesystem = {
        follow_current_file = { enabled = true },
        hijack_netrw_behavior = "open_default", -- :e folder opens it here, not in the window of a file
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
