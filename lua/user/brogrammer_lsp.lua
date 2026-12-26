-- What language servers add to the colors of colors/brogrammer.lua (:help lsp-semantic-highlight).
--
-- Treesitter already colors the code, and a server's colors go on top of that. So the rule here is that a server
-- adds what treesitter cannot know, such as that a name is an enum member, but never contradicts it. Otherwise
-- colors would change a moment after a file opens. A token that is not listed keeps the color of treesitter,
-- or the link that Neovim gives it by default: classes and other types, functions and decorators.

local c = require "user.brogrammer_colors"

local groups = {}

-- Neovim colors these by default, but less precisely than treesitter. For example, MAX_SIZE is only a
-- "variable" to a server, `def` a "keyword" like all others, and std a "namespace".
for _, token in ipairs {
  "variable",
  "parameter",
  "property",
  "namespace",
  "keyword",
  "modifier",
  "operator",
  "comment",
  "string",
  "number",
  "regexp",
  "method.python", -- __init__ has another color than other methods
  "macro.c", -- the names of constants and those of functions differ
  "macro.cpp",
  "macro.cs", -- #if in C#
} do
  groups["@lsp.type." .. token] = {}
end

-- By color: tokens that Neovim does not know, because they are not in the standard. From the sources of
-- rust-analyzer, clangd, basedpyright, zls (Zig), jdtls (Java), Roslyn (C#) and tinymist (Typst).
local links = {
  ["@type"] = { "typeAlias", "union", "concept", "record", "delegate" },
  ["@type.builtin"] = { "builtinType" },
  ["@function.macro"] = { "macro", "procMacro", "macroBang" },
  ["@function.builtin"] = { "builtin" },
  ["@constant"] = { "enumMember", "const", "constParameter", "static", "errorTag" },
  ["@constant.builtin"] = { "keywordLiteral" },
  ["@boolean"] = { "boolean", "bool" },
  ["@character"] = { "character" },
  ["@string.escape"] = { "escapeSequence", "escape" },
  ["@punctuation.special"] = { "formatSpecifier" }, -- the {} in println!("{}")
  ["@keyword.modifier"] = { "lifetime" }, -- 'a in Rust
  ["@variable.builtin"] = { "selfKeyword", "selfTypeKeyword", "selfParameter", "clsParameter" },
  ["@variable.member"] = { "recordComponent", "annotationMember", "event" },
  ["@attribute"] = { "attribute", "attributeBracket", "builtinAttribute", "derive", "deriveHelper", "annotation" },
  ["@markup.heading"] = { "heading" },
  ["@markup.link.url"] = { "link" },
  ["@markup.link.label"] = { "ref" },
  ["@markup.raw"] = { "raw" },
  ["@markup.list"] = { "marker" },
}
for target, tokens in pairs(links) do
  for _, token in ipairs(tokens) do
    groups["@lsp.type." .. token] = { link = target }
  end
end

local wrong = { sp = c.red, undercurl = true }
groups["@lsp.type.unresolvedReference"] = wrong
groups["@lsp.type.invalidEscapeSequence"] = wrong
groups["@lsp.mod.deprecated"] = { link = "DiagnosticDeprecated" }
groups["@lsp.mod.strong"] = { link = "@markup.strong" }
groups["@lsp.mod.emph"] = { link = "@markup.italic" }

-- Combinations of a type and a modifier. "builtin" is from basedpyright: int, print.
for _, token in ipairs { "class", "type", "function" } do
  local target = token == "function" and "@function.builtin" or "@type.builtin"
  groups["@lsp.typemod." .. token .. ".builtin"] = { link = target }
end
groups["@lsp.typemod.function.defaultLibrary"] = { link = "@function.builtin" }
groups["@lsp.typemod.variable.callable"] = { link = "@function" } -- a closure in a variable

return groups
