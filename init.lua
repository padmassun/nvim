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

require "user.options"
require("user.key_descriptions").setup()
require "user.keybinds"
require("user.diagnostics").setup()
require "user.run_python"
require "user.conveniences"
vim.cmd.colorscheme "brogrammer"

-- :Reload uses all changes in this config: Neovim starts again by itself, and lua/user/session.lua brings the files
-- back. The Claude in tmux keeps running. One inside Neovim ends, and Ctrl+G then continues its conversation.
vim.api.nvim_create_user_command("Reload", function()
  local terminal = package.loaded["claudecode.terminal"]
  if terminal and terminal.get_active_terminal_bufnr() then
    local question = "This ends the Claude inside Neovim. Ctrl+G continues its conversation afterwards."
    if vim.fn.confirm(question, "&Reload\n&Cancel", 2) ~= 1 then return end
  end
  if require("user.session").is_saved() then
    vim.cmd "confirm restart!"
  else
    vim.cmd "Neotree close" -- it would come back as an empty window
    vim.cmd "confirm restart" -- Neovim itself brings the files back
  end
end, { desc = "Start Neovim again with the changes in this config" })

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
