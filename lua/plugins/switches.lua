-- Switches for what you see, under <Leader>u. The key popup shows with an icon whether each one is on.

-- For all windows with files, and for the files that you open later (options.lua)
local function set_relative_numbers(is_on)
  vim.go.relativenumber = is_on
  for _, window in ipairs(vim.api.nvim_list_wins()) do
    if vim.wo[window].number then vim.wo[window].relativenumber = is_on end
  end
end

local function set_auto_pairs(is_on)
  local auto_pairs = require "nvim-autopairs"
  if is_on then
    auto_pairs.enable()
  else
    auto_pairs.disable()
  end
end

local function has_auto_pairs()
  local auto_pairs = package.loaded["nvim-autopairs"] -- on, but not loaded before you type
  return not (auto_pairs and auto_pairs.state.disabled)
end

local function has_rendered_markdown()
  local markdown = package.loaded["render-markdown"] -- on, but not loaded before you open a Markdown file
  return not markdown or markdown.get()
end

local function set_rendered_markdown(is_on) require("render-markdown").set(is_on) end

local function add_switches()
  local toggle = require("snacks").toggle
  local diagnostics = require "user.diagnostics"

  local function options(name)
    return {
      name = name,
      wk_desc = { enabled = "", disabled = "" },
      notify = function(is_on) vim.notify(name:gsub("[%[%]]", "") .. (is_on and ": on" or ": off")) end,
    }
  end
  local function switch(name, get, set)
    return toggle.new(vim.tbl_extend("error", options(name), { get = get, set = set }))
  end

  toggle.option("wrap", options "[W]rap long lines"):map "<Leader>uw"
  toggle.option("spell", options "[S]pell check"):map "<Leader>us"
  -- snacks has these two itself, but with its own names
  local indent, words = require("snacks").indent, require("snacks").words
  switch("Indent [g]uides", function() return indent.enabled end, function(is_on)
    if is_on then
      indent.enable()
    else
      indent.disable()
    end
  end):map "<Leader>ug"
  switch("Same wo[r]d highlight", function() return words.enabled end, function(is_on)
    if is_on then
      words.enable()
    else
      words.disable()
    end
  end):map "<Leader>ur"
  switch("Type [h]ints", diagnostics.has_hints, diagnostics.set_hints):map "<Leader>uh"
  switch("Error messages ([d]iagnostics)", diagnostics.has_errors, diagnostics.set_errors):map "<Leader>ud"
  switch("Relative line [n]umbers", function() return vim.go.relativenumber end, set_relative_numbers):map "<Leader>un"
  switch("[A]uto-close brackets", has_auto_pairs, set_auto_pairs):map "<Leader>ua"
  switch("Rendered [m]arkdown", has_rendered_markdown, set_rendered_markdown):map "<Leader>um"
end

---@type LazySpec
return {
  "folke/snacks.nvim",
  opts = function() vim.api.nvim_create_autocmd("User", { pattern = "VeryLazy", once = true, callback = add_switches }) end,
}
