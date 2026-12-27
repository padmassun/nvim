-- Shows what changed in a plan of Claude from one answer to the next (<Leader>ap).
--
-- claude/record_plan.py saves a version of the plan before each question. The left side is one version and the right
-- side the next one. It is the diff view of the review (claude_diff_view.lua) with the same keys, where an answer takes the
-- place of a file. Nothing can be changed here.

local M = {}

local function notify(message) vim.notify(message, vim.log.levels.INFO, { title = "Plan changes" }) end

local function read_lines(path)
  local file = io.open(path, "rb")
  if not file then return nil end
  local text = file:read "*a"
  file:close()
  return vim.split((text:gsub("\n$", "")), "\n", { plain = true })
end

local function read_json(path)
  local lines = read_lines(path)
  if not lines then return nil end
  local ok, data = pcall(vim.json.decode, table.concat(lines, "\n"))
  return ok and data or nil
end

local function versions_folder() return (vim.env.XDG_CACHE_HOME or vim.fn.expand "~/.cache") .. "/claude-plans" end

-- The versions of one plan, the oldest first
local function versions_in(folder)
  local versions = {}
  for _, path in ipairs(vim.fn.glob(folder .. "/[0-9]*.md", true, true)) do
    local data = read_json((path:gsub("%.md$", ".json"))) or {}
    table.insert(versions, { path = path, name = data.name or "", saved = data.saved or 0 })
  end
  table.sort(versions, function(a, b) return a.path < b.path end)
  return versions
end

-- All plans with versions, the last changed first
local function find_plans()
  local plans = {}
  for _, file in ipairs(vim.fn.glob(versions_folder() .. "/*/plan.json", true, true)) do
    local data = read_json(file)
    local versions = versions_in(vim.fs.dirname(file))
    if data and #versions > 0 then
      local lines = read_lines(versions[#versions].path) or {}
      local title = (lines[1] or ""):gsub("^#+%s*", "")
      local copy
      for _, line in ipairs(lines) do
        copy = copy or line:match "^%*%*Copy:%*%*%s+`([^`]+)`"
      end
      table.insert(plans, { path = data.path, copy = copy, title = title, versions = versions })
    end
  end
  table.sort(plans, function(a, b) return a.versions[#a.versions].saved > b.versions[#b.versions].saved end)
  return plans
end

local function describe(plan, number)
  local version = plan.versions[number]
  return ("%d  %s  %s"):format(number, os.date("%d %b %H:%M", version.saved), version.name)
end

local open_version

local function open_buffer(plan, number)
  local bufnr = vim.api.nvim_create_buf(false, true)
  local lines = number > 0 and read_lines(plan.versions[number].path) or {}
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
  vim.bo[bufnr].bufhidden = "hide"
  vim.bo[bufnr].filetype = "markdown"
  vim.bo[bufnr].modifiable = false
  -- Not bufhidden=wipe, which crashes Neovim with rendered Markdown: see open_scratch_buffer in claude_review.lua
  vim.api.nvim_create_autocmd("BufHidden", {
    buffer = bufnr,
    callback = vim.schedule_wrap(function()
      if vim.api.nvim_buf_is_valid(bufnr) and #vim.fn.win_findbuf(bufnr) == 0 then
        vim.api.nvim_buf_delete(bufnr, { force = true })
      end
    end),
  })
  return bufnr
end

local function title_of(plan, number, side)
  local text = number > 0 and describe(plan, number) or "nothing: this is the first version"
  return ((" %s: %s"):format(side, text):gsub("%%", "%%%%"))
end

-- Opens the answer before or after in place of this one. Returns false when there is none.
local function open_other_version(view, direction, start_at_end)
  local number = view.number + direction
  if not view.plan.versions[number] then return false end
  vim.cmd "tabclose"
  open_version(view.plan, number, start_at_end)
  return true
end

local function choose_version(view)
  local numbers = {}
  for number = #view.plan.versions, 1, -1 do
    table.insert(numbers, number)
  end
  vim.ui.select(numbers, {
    prompt = "Changes of which answer?",
    format_item = function(number) return describe(view.plan, number) end,
  }, function(number)
    if not number or not vim.api.nvim_win_is_valid(view.after_window) then return end
    vim.api.nvim_set_current_win(view.after_window)
    vim.cmd "tabclose"
    open_version(view.plan, number)
  end)
end

local function show_keys()
  local window = vim.api.nvim_get_current_win()
  require("user.panels").set_colors()
  require("user.panels").show_keys({}, {
    {
      "Go to",
      {
        { { "n" }, "Next change, then the next answer" },
        { { "b" }, "Previous change, then the answer before" },
        { { "N", ">" }, "Next answer" },
        { { "B", "<" }, "Answer before this one" },
        { { "L" }, "List of the answers" },
      },
    },
    {
      "View",
      {
        { { "t" }, "Toggle side by side / line by line" },
        { { "f" }, "Fold or unfold unchanged lines" },
        { { "m" }, "Rendered Markdown / plain text" },
        { { "q" }, "Close" },
      },
    },
  }, function()
    if vim.api.nvim_win_is_valid(window) then vim.api.nvim_set_current_win(window) end
  end)
end

-- The keys that differ from those of the review. n, b, t, f and q are the same.
local function map_keys(view)
  local function go(direction)
    return function()
      if not open_other_version(view, direction) then
        notify(direction > 0 and "This is the newest version" or "This is the first version")
      end
    end
  end
  local function no_answer() notify "Only for reading: you answer the plan in Claude" end
  local keys = {
    N = { go(1), "Next answer" },
    [">"] = { go(1), "Next answer" },
    B = { go(-1), "Answer before this one" },
    ["<"] = { go(-1), "Answer before this one" },
    L = { function() choose_version(view) end, "List of the answers" },
    ["?"] = { show_keys, "Show the keys" },
  }
  for _, key in ipairs { "a", "s", "d", "r", "u" } do
    keys[key] = { no_answer, "Not in a plan" }
  end
  for _, bufnr in ipairs { view.before_buffer, view.after_buffer } do
    for key, mapping in pairs(keys) do
      vim.keymap.set("n", key, mapping[1], { buffer = bufnr, nowait = true, desc = mapping[2] })
    end
  end
end

-- Shows what one answer changed, in a tab of its own, with the diff view of the review
open_version = function(plan, number, start_at_end)
  local diff_view = require "user.claude_diff_view"
  local view = { kind = "plan", plan = plan, number = number, path = plan.path }
  view.before_buffer, view.after_buffer = open_buffer(plan, number - 1), open_buffer(plan, number)

  vim.cmd "tab split"
  view.before_window = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(view.before_window, view.before_buffer)
  vim.cmd "rightbelow vsplit"
  view.after_window = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(view.after_window, view.after_buffer)
  vim.cmd "wincmd ="
  for window, title in pairs {
    [view.before_window] = title_of(plan, number - 1, "BEFORE"),
    [view.after_window] = title_of(plan, number, "AFTER"),
  } do
    vim.api.nvim_win_call(window, function() vim.cmd "diffthis" end)
    vim.wo[window][0].winbar = title
  end

  view.close = function() vim.cmd "tabclose" end
  view.may_change = function() return false end
  view.open_other_file = function(direction, at_end) return open_other_version(view, direction, at_end) end
  view.show_inline_title = function(window) vim.wo[window][0].winbar = title_of(plan, number, "CHANGED BY") end
  diff_view.attach(view)
  map_keys(view)

  local is_detached = false
  vim.api.nvim_create_autocmd({ "BufHidden", "BufWipeout" }, {
    buffer = view.before_buffer,
    callback = function()
      if is_detached then return end
      is_detached = true
      diff_view.detach(view)
    end,
  })
  if start_at_end then
    diff_view.go_to_last_change(view)
  else
    diff_view.go_to_first_change(view)
  end
end

local function show_plan(plan) open_version(plan, #plan.versions) end

-- The plan in the current window, or else the last changed one
function M.show()
  local plans = find_plans()
  if #plans == 0 then return notify "No versions of a plan yet. Claude saves one before each question." end
  local current = vim.uv.fs_realpath(vim.api.nvim_buf_get_name(0))
  for _, plan in ipairs(plans) do
    local copy = plan.copy and vim.uv.fs_realpath(vim.fn.expand(plan.copy))
    if current and (plan.path == current or copy == current) then return show_plan(plan) end
  end
  show_plan(plans[1])
end

function M.choose()
  local plans = find_plans()
  if #plans == 0 then return notify "No versions of a plan yet. Claude saves one before each question." end
  vim.ui.select(plans, {
    prompt = "Which plan?",
    format_item = function(plan) return ("%s  (%d versions)"):format(plan.title, #plan.versions) end,
  }, function(plan)
    if plan then show_plan(plan) end
  end)
end

return M
