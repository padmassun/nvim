-- Claude Code integration. The plugin and its mappings come from
-- astrocommunity.ai.claudecode-nvim (see lua/community.lua); this only adds to them.

local toggle_key = "<C-g>"

-- claude/statusline.py writes Claude's token and limit usage here for our status line
local status_file = ("%s/claude-status-%d.txt"):format(vim.fn.stdpath "cache", vim.fn.getpid())
local claude_status = ""

-- Claude keeps the conversations of a folder under its config folder, in a folder named after the path
local function has_saved_conversation()
  local config_folder = vim.env.CLAUDE_CONFIG_DIR or vim.fn.expand "~/.claude"
  local project = vim.fn.getcwd():gsub("[^%w]", "-")
  return #vim.fn.glob(("%s/projects/%s/*.jsonl"):format(config_folder, project), true, true) > 0
end

-- The first open after Neovim starts continues the last conversation of the folder. A running Claude is
-- only shown again, and after it exits, the next open starts a new conversation.
local opened_before = false
local function open_claude()
  local is_running = require("claudecode.terminal").get_active_terminal_bufnr() ~= nil
  local continue = not opened_before and not is_running and has_saved_conversation()
  opened_before = true
  vim.cmd(continue and "ClaudeCodeOpen --continue" or "ClaudeCodeOpen")
end

-- Show Claude and add the current line (or the selected lines) to its prompt as an @mention
local function show_claude_with_cursor_context()
  local file_path = vim.api.nvim_buf_get_name(0)
  local is_file = vim.bo.buftype == "" and vim.uv.fs_stat(file_path) ~= nil
  local first_line, last_line = vim.fn.line "v", vim.fn.line "."
  if first_line > last_line then
    first_line, last_line = last_line, first_line
  end

  require("user.claude_window").close_in_other_tabs()
  open_claude()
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
    init = function()
      require("user.claude_review").setup_proposals()
      require("user.claude_window").setup()
    end,
    keys = {
      { toggle_key, show_claude_with_cursor_context, mode = { "n", "i", "x" }, desc = "Show Claude with current line" },
      -- Same key as "Send selection" in visual mode, but for the file under the cursor in the file tree
      { "<Leader>as", "<cmd>ClaudeCodeTreeAdd<cr>", desc = "Add file to Claude", ft = "neo-tree" },
      { "<Leader>al", function() require("user.claude_review").show_changes() end, desc = "List Claude's changes" },
      {
        "<Leader>aL",
        function() require("user.claude_review").choose_session() end,
        desc = "List changes of a session",
      },
    },
    opts = {
      -- Edits files without asking. The changes are reviewed afterwards with <Leader>al.
      terminal_cmd = "claude --permission-mode acceptEdits",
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

      -- Lowercase for the current file, capital for all. They answer the edits that Claude proposes,
      -- or else work on the changes in the review list.
      local review = require "user.claude_review"
      opts.mappings.n["<Leader>aa"] = { review.accept_current, desc = "Accept current file" }
      opts.mappings.n["<Leader>aA"] = { review.accept_all, desc = "Accept all changes" }
      opts.mappings.n["<Leader>ay"] =
        { function() require("user.claude_diff_view").accept_change() end, desc = "Accept this change" }
      opts.mappings.n["<Leader>an"] =
        { function() require("user.claude_diff_view").reject_change() end, desc = "Reject this change" }
      opts.mappings.n["<Leader>at"] =
        { function() require("user.claude_diff_view").toggle_layout() end, desc = "Toggle side by side / line by line" }
      opts.mappings.n["<Leader>ad"] = { review.deny_current, desc = "Deny current file" }
      opts.mappings.n["<Leader>au"] = { function() require("user.claude_review").undo() end, desc = "Undo last answer" }
      opts.mappings.n["<Leader>ah"] =
        { function() require("user.claude_review").show_history() end, desc = "History of your answers" }
      opts.mappings.n["<Leader>aD"] = { review.deny_all, desc = "Deny all changes" }
    end,
  },
  {
    "rebelot/heirline.nvim",
    opts = function(_, opts)
      -- AstroNvim sets its title bar again whenever a file finishes loading. Keep the BEFORE and AFTER
      -- titles of the Claude diffs (see set_title in claude_review.lua).
      opts.opts = opts.opts or {}
      local is_disabled = opts.opts.disable_winbar_cb
      opts.opts.disable_winbar_cb = function(args)
        local diff_title = vim.w.claude_diff_title
        if diff_title and diff_title.buffer == vim.api.nvim_get_current_buf() then return true end
        return is_disabled ~= nil and is_disabled(args)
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
