-- Entry point: options and keys first, then the plugins in lua/plugins/ (one file per feature).

-- Use the newer Node.js from ~/.local/opt/node inside Neovim: the HTML, CSS, JSON and TypeScript
-- language servers and prettierd do not run on the system's Node 12
local node_folder = vim.fn.expand "~/.local/opt/node/bin"
if vim.fn.isdirectory(node_folder) == 1 then
  vim.env.PATH = node_folder .. (vim.fn.has "win32" == 1 and ";" or ":") .. vim.env.PATH
end

-- Mason's tools, such as language servers. Last, so that tools installed in another way win.
vim.env.PATH = vim.env.PATH .. (vim.fn.has "win32" == 1 and ";" or ":") .. vim.fn.stdpath "data" .. "/mason/bin"

-- Must be set before any key that uses <Leader>
vim.g.mapleader = " "
vim.g.maplocalleader = ","

local function load_settings(theme)
  require "user.options"
  require("user.key_descriptions").setup()
  require "user.keybinds"
  require("user.diagnostics").setup()
  require "user.run_python"
  vim.cmd.colorscheme(theme)
end
load_settings "brogrammer"

-- :Reload uses changes in the files above, and in the theme, without a restart. Not those in lua/plugins/ and in code
-- that keeps something while Neovim runs, such as an open review: for these there is :restart!
local keeps_running = { "claude_", "cursor_trail", "file_list", "language_servers", "session" }
vim.api.nvim_create_user_command("Reload", function()
  if vim.bo.buftype ~= "" then
    vim.notify("Go to a file first, because this also sets the options of the window", vim.log.levels.WARN)
    return
  end
  for name in pairs(package.loaded) do
    local module = name:match "^user%.(.+)"
    local is_kept = module and vim.iter(keeps_running):any(function(start) return vim.startswith(module, start) end)
    if module and not is_kept then package.loaded[name] = nil end
  end
  -- The indentation belongs to the file, not to the settings
  local indentation = {}
  for _, option in ipairs { "tabstop", "shiftwidth", "softtabstop", "expandtab" } do
    indentation[option] = vim.bo[option]
  end
  local ok, problem = pcall(load_settings, vim.g.colors_name)
  for option, value in pairs(indentation) do
    vim.bo[option] = value
  end
  if ok then
    vim.notify "Settings, keys and colors are loaded again"
  else
    vim.notify("Not everything is loaded again:\n" .. problem, vim.log.levels.ERROR)
  end
end, { desc = "Load the settings, keys and colors again" })

-- Not lazy.nvim's usual folder and lock file, which the AstroNvim config on the `astrovim` branch uses
local data_folder = vim.fn.stdpath "data"
local plugin_folder = data_folder .. "/lazy-own"
local lazy_path = plugin_folder .. "/lazy.nvim"

if not vim.uv.fs_stat(lazy_path) then
  local url = "https://github.com/folke/lazy.nvim.git"
  local output = vim.fn.system { "git", "clone", "--filter=blob:none", "--branch=stable", url, lazy_path }
  if vim.v.shell_error ~= 0 then
    vim.api.nvim_echo({ { "Could not download lazy.nvim:\n" .. output, "ErrorMsg" } }, true, {})
    return
  end
end
vim.opt.rtp:prepend(lazy_path)

-- Plugins set their keys at the start and when they load. The ones in keybinds.lua win, so set them again after that.
vim.api.nvim_create_autocmd("User", {
  pattern = { "LazyDone", "LazyLoad" },
  callback = function()
    package.loaded["user.keybinds"] = nil
    require "user.keybinds"
  end,
})

require("lazy").setup {
  spec = { { import = "plugins" } },
  root = plugin_folder,
  lockfile = data_folder .. "/lazy-own-lock.json",
  rocks = { enabled = false },
  change_detection = { notify = false },
}
