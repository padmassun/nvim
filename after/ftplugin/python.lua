-- ]] and [[ go to each def and class, also inside a class, and ]m and [m only to those that are not indented. In Neovim it
-- is the other way around. Not in lua/user/keybinds.lua, because Neovim sets its own keys each time a Python file opens.

local descriptions = {
  ["]]"] = "Next def or class",
  ["[["] = "Previous def or class",
  ["]m"] = "Next def or class, not indented",
  ["[m"] = "Previous def or class, not indented",
}

local function swap(mode, first_key, second_key)
  local first = vim.fn.maparg(first_key, mode, false, true)
  local second = vim.fn.maparg(second_key, mode, false, true)
  if first.buffer ~= 1 or second.buffer ~= 1 then return end
  first.lhs, second.lhs = second.lhs, first.lhs
  first.lhsraw, second.lhsraw = second.lhsraw, first.lhsraw
  first.desc, second.desc = descriptions[second_key], descriptions[first_key]
  vim.fn.mapset(first)
  vim.fn.mapset(second)
end

for _, mode in ipairs { "n", "x", "o" } do
  swap(mode, "]]", "]m")
  swap(mode, "[[", "[m")
end
