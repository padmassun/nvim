-- Claude Code integration. The plugin and its <Leader>A mappings come from
-- astrocommunity.ai.claudecode-nvim (see lua/community.lua); this only adds to them.

---@type LazySpec
return {
  "coder/claudecode.nvim",
  keys = {
    -- Same key as "Send selection" in visual mode, but for the file under the cursor in the file tree
    { "<Leader>As", "<cmd>ClaudeCodeTreeAdd<cr>", desc = "Add file to Claude", ft = "neo-tree" },
  },
}
