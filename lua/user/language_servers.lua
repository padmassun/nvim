-- The language servers: which ones, their settings, and the keys in files that have one.
-- lua/plugins/language-servers.lua installs and starts them.

local M = {}

-- The Python with the packages of the project: the active environment, then one in the project folder
local function find_python(root)
  local is_windows = vim.fn.has "win32" == 1
  local folders = { vim.env.VIRTUAL_ENV }
  if root then vim.list_extend(folders, { root .. "/.venv", root .. "/venv" }) end
  for _, folder in ipairs(folders) do
    local python = folder .. (is_windows and "/Scripts/python.exe" or "/bin/python")
    if vim.fn.executable(python) == 1 then return python end
  end
  -- On Windows, "python3" can be a placeholder that only opens the Microsoft Store
  local names = is_windows and { "python", "python3" } or { "python3", "python" }
  local python = vim.fn.exepath(names[1])
  return python ~= "" and python or vim.fn.exepath(names[2])
end

local typescript_settings = {
  updateImportsOnFileMove = { enabled = "always" },
  inlayHints = {
    enumMemberValues = { enabled = true },
    functionLikeReturnTypes = { enabled = true },
    parameterNames = { enabled = "literals" },
    parameterTypes = { enabled = true },
    propertyDeclarationTypes = { enabled = true },
    variableTypes = { enabled = true },
  },
}

-- Emmet asks for a request after every letter, and does not say that its answer is only for the text so far. With both,
-- blink.cmp shows no suggestions, or old ones. So only its symbols start a request, and the next letter asks again.
-- Inside a tag such as "<di", it would add a second "<".
local function correct_emmet(client)
  client.server_capabilities.completionProvider.triggerCharacters = { ">", ")", "]", "}", "@", "*", "$", "+" }
  local request = client.request
  client.request = function(self, method, params, handler, ...)
    if method == "textDocument/completion" and handler then
      local original_handler = handler
      local is_in_tag = vim.api.nvim_get_current_line():sub(1, vim.api.nvim_win_get_cursor(0)[2]):find "<[^>]*$"
      handler = function(problem, items, ...)
        if vim.islist(items) then items = { isIncomplete = true, items = is_in_tag and {} or items } end
        return original_handler(problem, items, ...)
      end
    end
    return request(self, method, params, handler, ...)
  end
end

-- By the name in nvim-lspconfig, which knows how to start them:
--   package     the name in Mason
--   command     the program, to see whether it is installed
--   needs_node  it runs with Node.js
--   config      what is different from nvim-lspconfig
M.servers = {
  basedpyright = {
    package = "basedpyright",
    command = "basedpyright-langserver",
    config = {
      before_init = function(_, config)
        config.settings.python =
          vim.tbl_extend("force", config.settings.python or {}, { pythonPath = find_python(config.root_dir) })
      end,
      settings = {
        basedpyright = {
          analysis = {
            typeCheckingMode = "basic",
            autoImportCompletions = true,
            diagnosticSeverityOverrides = {
              reportUnusedImport = "information",
              reportUnusedFunction = "information",
              reportUnusedVariable = "information",
              reportGeneralTypeIssues = "none",
              reportOptionalMemberAccess = "none",
              reportOptionalSubscript = "none",
              reportPrivateImportUsage = "none",
            },
          },
        },
      },
    },
  },
  html = {
    package = "html-lsp",
    command = "vscode-html-language-server",
    needs_node = true,
    config = { filetypes = { "html", "htmldjango" } },
  },
  cssls = { package = "css-lsp", command = "vscode-css-language-server", needs_node = true },
  emmet_ls = { package = "emmet-ls", command = "emmet-ls", needs_node = true, config = { on_init = correct_emmet } },
  vtsls = {
    package = "vtsls",
    command = "vtsls",
    needs_node = true,
    config = { settings = { typescript = typescript_settings, javascript = typescript_settings } },
  },
  jsonls = {
    package = "json-lsp",
    command = "vscode-json-language-server",
    needs_node = true,
    config = {
      before_init = function(_, config) config.settings.json.schemas = require("schemastore").json.schemas() end,
      settings = { json = { validate = { enable = true } } },
    },
  },
  lua_ls = {
    package = "lua-language-server",
    command = "lua-language-server",
    config = { settings = { Lua = { hint = { enable = true }, workspace = { checkThirdParty = false } } } },
  },
}

-- For lua/plugins/formatting.lua, and the program that lua/plugins/treesitter.lua builds the languages with
local tools = {
  black = { package = "black", command = "black" },
  isort = { package = "isort", command = "isort" },
  prettier = { package = "prettier", command = "prettier", needs_node = true },
  stylua = { package = "stylua", command = "stylua" },
  ["tree-sitter"] = { package = "tree-sitter-cli", command = "tree-sitter" },
}

local function show(kind)
  return function() require("user.code_places").show(kind) end
end

-- { mode, key, function, what it does, what the server must be able to do }
local keys = {
  { "n", "K", vim.lsp.buf.hover, "Documentation of word", "textDocument/hover" },
  { "n", "gd", show "definition", "Go to definition", "textDocument/definition" },
  {
    "n",
    "<Leader>ll",
    function() require("user.peek_definition").show() end,
    "[L]ist definition",
    "textDocument/definition",
  },
  { "n", "gy", show "type_definition", "Go to the type", "textDocument/typeDefinition" },
  { "n", "gI", show "implementation", "Go to implementation", "textDocument/implementation" },
  { "n", "gD", show "declaration", "Go to declaration", "textDocument/declaration" },
  { "n", "<Leader>lr", function() require("user.rename").start() end, "Rename", "textDocument/rename" },
  { "n", "<F2>", function() require("user.rename").start() end, "Rename", "textDocument/rename" },
  { { "n", "x" }, "<Leader>la", vim.lsp.buf.code_action, "Suggested fixes", "textDocument/codeAction" },
  {
    "n",
    "<Leader>lR",
    show "references",
    "Where it is used",
    "textDocument/references",
  },
}

local function set_keys(event)
  local client = vim.lsp.get_client_by_id(event.data.client_id)
  if not client then return end
  for _, key in ipairs(keys) do
    local mode, lhs, run, description, method = unpack(key)
    for _, one_mode in
      ipairs(client:supports_method(method, event.buf) and (type(mode) == "table" and mode or { mode }) or {})
    do
      -- A key that keybinds.lua uses is not "buffer", and stays as it is
      local existing = vim.fn.maparg(lhs, one_mode, false, true)
      if not existing.lhs or existing.buffer == 1 then
        vim.keymap.set(one_mode, lhs, function() run() end, { buffer = event.buf, desc = description })
      end
    end
  end
end

-- After the cursor went to the click. Only for a click on a letter: not beside the text or on a status line.
local function is_click_on_code(method)
  local mouse, window = vim.fn.getmousepos(), vim.api.nvim_get_current_win()
  if mouse.winid ~= window or mouse.line ~= vim.api.nvim_win_get_cursor(window)[1] then return false end
  if mouse.wincol <= vim.fn.getwininfo(window)[1].textoff then return false end
  if mouse.column > #vim.api.nvim_get_current_line() then return false end
  return #vim.lsp.get_clients { bufnr = 0, method = method } > 0
end

-- Ctrl+click
function M.follow_click()
  if is_click_on_code "textDocument/definition" then require("user.code_places").show "definition" end
end

local DOUBLE_CLICK_TIME = 300 -- in milliseconds
local last_click = 0

-- A click, when the button is released: the popup of K, but a second click does not go into it.
-- Waits first: a double click selects the word, and a drag selects text.
function M.hover_click()
  last_click = last_click + 1
  if not is_click_on_code "textDocument/hover" then return end
  local click, window, buffer = last_click, vim.api.nvim_get_current_win(), vim.api.nvim_get_current_buf()
  local cursor = vim.api.nvim_win_get_cursor(window)
  local letter = vim.api.nvim_get_current_line():sub(cursor[2] + 1, cursor[2] + 1)
  if not letter:match "[%w_\128-\255]" then return end
  vim.defer_fn(function()
    if click ~= last_click or vim.fn.mode() ~= "n" then return end
    if vim.api.nvim_get_current_win() ~= window or vim.api.nvim_get_current_buf() ~= buffer then return end
    if not vim.deep_equal(vim.api.nvim_win_get_cursor(window), cursor) then return end
    vim.lsp.buf.hover { silent = true, focus = false }
  end, DOUBLE_CLICK_TIME)
end

-- Also called for one server after it was installed: files that are already open get it too
local function start(name)
  local server = M.servers[name]
  if vim.fn.executable(server.command) == 0 then return end
  if server.needs_node and vim.fn.executable "node" == 0 then return end
  vim.lsp.enable(name)
end

function M.setup()
  vim.api.nvim_create_autocmd("LspAttach", {
    group = vim.api.nvim_create_augroup("user_language_servers", { clear = true }),
    callback = set_keys,
  })
  for name, server in pairs(M.servers) do
    if server.config then vim.lsp.config(name, server.config) end
    start(name)
  end
end

-- Installs the missing servers and tools with Mason. The installed ones keep their version; :Mason updates them.
function M.install_missing()
  local registry = require "mason-registry"
  local missing = {}
  for name, server in pairs(vim.tbl_extend("error", M.servers, tools)) do
    local can_install = not server.needs_node or vim.fn.executable "npm" == 1
    if can_install and vim.fn.executable(server.command) == 0 then missing[name] = server end
  end
  if vim.tbl_isempty(missing) then return end
  registry.refresh(function()
    for name, server in pairs(missing) do
      local found, package = pcall(registry.get_package, server.package)
      if found and not package:is_installing() then
        vim.notify("Installing " .. server.package)
        package:install({}, function(success)
          vim.schedule(function()
            if success then
              if M.servers[name] then start(name) end
              vim.api.nvim_exec_autocmds("User", { pattern = "ToolInstalled:" .. name })
              return
            end
            vim.notify("Could not install " .. server.package .. ", see :Mason", vim.log.levels.WARN)
          end)
        end)
      end
    end
  end)
end

return M
