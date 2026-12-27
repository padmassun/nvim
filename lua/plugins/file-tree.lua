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

local function toggle_pin(state)
  local node = state.tree:get_node()
  if node.type ~= "file" then
    vim.notify("Only files can be pinned", vim.log.levels.WARN)
    return
  end
  require("user.file_list").toggle_pin_of(node.path)
end

-- At the right edge: whether a file is pinned and open, and then neo-tree's own sign for unsaved changes. A folder has
-- a pin when a pinned file is in it, but not the top folder, which would nearly always have one.
local function show_signs(config, node, state)
  local files, signs = require "user.file_list", {}
  if node.type == "file" then
    signs = files.signs_of(node.path)
  elseif node.type == "directory" and node:get_depth() > 1 then
    signs = files.signs_of_folder(node.path)
  end
  local parts = vim.tbl_map(function(sign) return { text = sign[1], highlight = sign[2] } end, signs)
  local unsaved = require("neo-tree.sources.common.components").modified(config, node, state)
  if unsaved.text then table.insert(parts, unsaved) end
  return parts
end

-- neo-tree has no place for these signs in the line of a folder
local function add_signs_to_folders(_, opts)
  local folder = vim.deepcopy(require("neo-tree.defaults").renderers.directory)
  for _, part in ipairs(folder) do
    if part[1] == "container" then table.insert(part.content, { "modified", zindex = 20, align = "right" }) end
  end
  opts.renderers = { directory = folder }
  require("neo-tree").setup(opts)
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
    config = add_signs_to_folders,
    opts = {
      popup_border_style = "", -- the one from 'winborder'
      window = {
        width = TREE_WIDTH,
        mappings = { ["<space>"] = "none" }, -- so that the Space keys work in the tree too
      },
      default_component_configs = { indent = { padding = 0 } },
      filesystem = {
        components = { modified = show_signs },
        window = {
          mappings = {
            ["p"] = { toggle_pin, desc = "Pin or unpin the file" },
            ["v"] = "paste_from_clipboard", -- the file from y or x, as in Ctrl+V. neo-tree itself has it on p.
          },
        },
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
