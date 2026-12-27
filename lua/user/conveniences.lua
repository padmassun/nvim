-- Small things that happen by themselves. init.lua loads this at the start.

local function on(event, name, options)
  options.group = vim.api.nvim_create_augroup("user_" .. name, { clear = true })
  vim.api.nvim_create_autocmd(event, options)
end

on("BufReadPost", "last_position", {
  desc = "Open a file at the line where you left it",
  callback = function(event)
    local buffer = event.buf
    if vim.b[buffer].went_to_last_position or buffer ~= vim.api.nvim_get_current_buf() then return end
    vim.b[buffer].went_to_last_position = true -- not again when the file is loaded again
    if vim.wo.diff or vim.bo[buffer].filetype:find "^git" then return end
    local mark = vim.api.nvim_buf_get_mark(buffer, '"')
    if mark[1] > 0 and mark[1] <= vim.api.nvim_buf_line_count(buffer) then
      pcall(vim.api.nvim_win_set_cursor, 0, mark)
    end
  end,
})

on("BufWritePre", "missing_folders", {
  desc = "Create the folders of a new file",
  callback = function(event)
    if vim.bo[event.buf].buftype ~= "" or event.match:find "^%w+:[\\/][\\/]" then return end -- such as scp://
    vim.fn.mkdir(vim.fs.dirname(vim.fs.abspath(event.match)), "p")
  end,
})

on("FileType", "close_with_q", {
  desc = "q closes windows that only show something",
  pattern = { "help", "qf", "man", "checkhealth" },
  callback = vim.schedule_wrap(function(event)
    if not vim.api.nvim_buf_is_valid(event.buf) then return end
    if vim.bo[event.buf].buftype == "" then return end -- a help file that you edit
    for _, key in ipairs(vim.api.nvim_buf_get_keymap(event.buf, "n")) do
      if key.lhs == "q" then return end
    end
    vim.keymap.set("n", "q", "<Cmd>close<CR>", { buffer = event.buf, nowait = true, desc = "Close window" })
  end),
})

-- The colors of a search go away with the first key that has nothing to do with searching
local search_keys = { ["<CR>"] = true, n = true, N = true, ["*"] = true, ["#"] = true, ["/"] = true, ["?"] = true }

vim.on_key(function(key, typed)
  if not typed or typed == "" or vim.v.hlsearch == 0 then return end -- "typed" is empty for what a mapping does
  local mode = vim.api.nvim_get_mode().mode:sub(1, 1)
  local is_searching
  if mode == "n" then
    is_searching = search_keys[vim.fn.keytrans(key)]
  elseif mode == "c" and vim.fn.keytrans(key) == "<CR>" then
    local command = vim.fn.getcmdline()
    is_searching = vim.fn.getcmdtype():find "[/?]" or command:find "^%%?s" or command:find "^'<,'>s"
  else
    return
  end
  if not is_searching then vim.v.hlsearch = 0 end
end, vim.api.nvim_create_namespace "user_search_colors")
