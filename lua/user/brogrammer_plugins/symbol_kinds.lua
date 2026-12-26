-- Colors for the kinds of symbols, such as functions and classes. Several plugins link their icons to these names,
-- which come from tokyonight. blink_cmp.lua and snacks.lua use the same colors.

local kinds = {
  green = { "Function", "Method", "Constructor" },
  blue = { "Class", "Interface", "Struct", "Enum", "Module", "Namespace", "Package", "TypeParameter", "Folder" },
  orange = { "Variable", "Field", "Property", "Reference", "Event" },
  purple = { "Constant", "Number", "Boolean", "EnumMember", "Null", "Value", "Unit", "Color" },
  yellow = { "String", "Text", "File", "Snippet", "Array", "Object" },
  red = { "Keyword", "Operator", "Key" },
}

return function(c)
  local groups = {}
  for color, names in pairs(kinds) do
    for _, name in ipairs(names) do
      groups["LspKind" .. name] = { fg = c[color] }
    end
  end
  return groups
end
