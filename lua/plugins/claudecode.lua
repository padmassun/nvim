-- Claude Code integration. The plugin and its mappings come from
-- astrocommunity.ai.claudecode-nvim (see lua/community.lua); this only adds to them.

local toggle_key = "<C-g>"

-- ~/.claude/statusline.py writes Claude's token and limit usage here for our status line
local status_file = ("%s/claude-status-%d.txt"):format(vim.fn.stdpath "cache", vim.fn.getpid())
local claude_status = ""

-- Show Claude and add the current line (or the selected lines) to its prompt as an @mention
local function show_claude_with_cursor_context()
  local file_path = vim.api.nvim_buf_get_name(0)
  local is_file = vim.bo.buftype == "" and vim.uv.fs_stat(file_path) ~= nil
  local first_line, last_line = vim.fn.line "v", vim.fn.line "."
  if first_line > last_line then
    first_line, last_line = last_line, first_line
  end

  vim.cmd "ClaudeCodeOpen"
  -- Claude counts lines from 0
  if is_file then require("claudecode").send_at_mention(file_path, first_line - 1, last_line - 1, "cursor") end
end

-- Lualine reads "%" as a special character, so it has to be doubled
local function claude_status_component() return (claude_status:gsub("%%", "%%%%")) end

local function start_reading_claude_status()
  vim.uv.new_timer():start(
    2000,
    2000,
    vim.schedule_wrap(function()
      local file = io.open(status_file)
      if not file then return end
      claude_status = "Claude " .. file:read "*a"
      file:close()
    end)
  )
  vim.api.nvim_create_autocmd("VimLeavePre", { callback = function() os.remove(status_file) end })
end

---@type LazySpec
return {
  {
    "coder/claudecode.nvim",
    -- Load at startup so Neovim is always registered as an IDE, also for a `claude` started in
    -- another terminal (connect that one with /ide)
    event = "VeryLazy",
    keys = {
      { toggle_key, show_claude_with_cursor_context, mode = { "n", "i", "x" }, desc = "Show Claude with current line" },
      -- Same key as "Send selection" in visual mode, but for the file under the cursor in the file tree
      { "<Leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", desc = "Add file to Claude", ft = "neo-tree" },
    },
    opts = {
      -- Ask before every edit, so each change opens as a diff to accept or deny
      terminal_cmd = "claude --permission-mode manual",
      env = { CLAUDE_NVIM_STATUS_FILE = status_file },
      terminal = {
        provider = "snacks", -- the floating window options below only work with snacks
        snacks_win_opts = {
          -- Same look as the lazygit window (<Leader>gg)
          position = "float",
          width = function() return math.min(vim.o.columns, math.max(80, vim.o.columns - 20)) end,
          height = function() return math.min(vim.o.lines, math.max(20, vim.o.lines - 10)) end,
          border = "single",
          backdrop = false,
          keys = {
            claude_hide = { toggle_key, function(self) self:hide() end, mode = { "n", "t" }, desc = "Hide Claude" },
          },
        },
      },
    },
  },
  {
    "AstroNvim/astrocore",
    opts = function(_, opts)
      -- Move the community mappings from <Leader>A to <Leader>a
      for _, mode in ipairs { "n", "v" } do
        local mappings = opts.mappings[mode] or {}
        for _, key in ipairs(vim.tbl_keys(mappings)) do
          local suffix = key:match "^<Leader>A(.*)$"
          if suffix then
            mappings["<Leader>a" .. suffix] = mappings[key]
            mappings[key] = nil
          end
        end
      end
    end,
  },
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      start_reading_claude_status()
      opts.sections = opts.sections or {}
      opts.sections.lualine_x = { claude_status_component, "encoding", "fileformat", "filetype" }
    end,
  },
}
