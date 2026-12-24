-- Source: https://github.com/rohit-kumar-j/dotfiles/blob/main/.config/nvim/lua/core/plugin_config/nvim-ufo.lua
-- https://www.reddit.com/r/neovim/comments/1emhivb/how_to_fold_only_2nd_or_nth_level_folds_in_a/

return {
  "kevinhwang91/nvim-ufo",
  enabled = true,
  event = "VeryLazy",
  dependencies = {
    "kevinhwang91/promise-async",
  },
  config = function()
    vim.o.foldlevelstart = 99
    vim.o.foldenable = true
    vim.o.foldlevel = 99

    local ufo = require "ufo"
    local folding = require "user.folding"

    -- zR/zM through ufo keep 'foldlevel' high, which manual folds need
    vim.keymap.set("n", "zR", ufo.openAllFolds, { desc = "Open all folds" })
    vim.keymap.set("n", "zM", ufo.closeAllFolds, { desc = "Close all folds" })

    -- Like VS Code's Ctrl+K Ctrl+N: fold only the regions at nesting level N; 0 unfolds everything
    for level = 1, 7 do
      vim.keymap.set(
        "n",
        "<leader>" .. level,
        function() folding.close_level(level) end,
        { desc = "Fold level " .. level }
      )
    end
    vim.keymap.set("n", "<leader>0", ufo.openAllFolds, { desc = "Unfold all" })

    local handler = function(virtText, lnum, endLnum, width, truncate)
      local newVirtText = {}
      local suffix = ("  ↙ %d "):format(endLnum - lnum)
      local sufWidth = vim.fn.strdisplaywidth(suffix)
      local targetWidth = width - sufWidth
      local curWidth = 0
      for _, chunk in ipairs(virtText) do
        local chunkText = chunk[1]
        local chunkWidth = vim.fn.strdisplaywidth(chunkText)
        if targetWidth > curWidth + chunkWidth then
          table.insert(newVirtText, chunk)
        else
          chunkText = truncate(chunkText, targetWidth - curWidth)
          local hlGroup = chunk[2]
          table.insert(newVirtText, { chunkText, hlGroup })
          chunkWidth = vim.fn.strdisplaywidth(chunkText)
          -- str width returned from truncate() may less than 2nd argument, need padding
          if curWidth + chunkWidth < targetWidth then
            suffix = suffix .. (" "):rep(targetWidth - curWidth - chunkWidth)
          end
          break
        end
        curWidth = curWidth + chunkWidth
      end
      table.insert(newVirtText, { suffix, "MoreMsg" })
      return newVirtText
    end

    -- Folds come from treesitter (see user/folding.lua), falling back to indentation
    ufo.setup {
      fold_virt_text_handler = handler,
      provider_selector = function() return { folding.get_folds, "indent" } end,
      preview = {
        win_config = {
          border = { "", "─", "", "", "", "─", "", "" },
          winhighlight = "Normal:Folded",
          winblend = 0,
        },
      },
    }
  end,
}
