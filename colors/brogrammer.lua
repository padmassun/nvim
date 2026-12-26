-- Brogrammer for Neovim: the editor and the code. The interface around them, including plugins, is in
-- lua/user/brogrammer_interface.lua, and all colors with their source in lua/user/brogrammer_colors.lua.

vim.cmd.highlight "clear"
vim.o.background = "dark"
vim.g.colors_name = "brogrammer"

local c = require "user.brogrammer_colors"

local groups = {
  -- Editor
  Normal = { fg = c.text, bg = c.background },
  Cursor = { fg = c.background, bg = c.text },
  CursorLine = { bg = c.current_line },
  CursorColumn = { bg = c.current_line },
  ColorColumn = { bg = c.gutter },
  LineNr = { fg = c.line_number, bg = c.gutter },
  CursorLineNr = { fg = c.yellow, bg = c.current_line, bold = true },
  SignColumn = { bg = c.gutter },
  FoldColumn = { fg = c.text, bg = c.gutter, bold = true }, -- brighter than the line numbers
  CursorLineFold = { fg = c.yellow, bg = c.current_line, bold = true },
  CursorLineSign = { bg = c.current_line },
  Folded = { fg = c.blue, bg = c.current_line },
  Visual = { bg = c.selection }, -- the code keeps its own colors
  Search = { fg = c.white, bg = c.search },
  CurSearch = { fg = c.black, bg = c.yellow }, -- the match under the cursor
  IncSearch = { fg = c.black, bg = c.yellow },
  MatchParen = { fg = c.yellow, bg = c.selection, bold = true },
  Substitute = { fg = c.black, bg = c.green }, -- the new text while you type :s/old/new
  NonText = { fg = c.line_number },
  Whitespace = { fg = c.line_number },
  SpecialKey = { fg = c.line_number },
  Conceal = { fg = c.comment },
  Directory = { fg = c.blue },
  Title = { fg = c.blue, bold = true },
  QuickFixLine = { bg = c.current_line, bold = true },

  -- Changes, also used by the Claude review
  DiffAdd = { bg = c.added },
  DiffDelete = { bg = c.removed },
  DiffChange = { bg = c.changed },
  DiffText = { bg = c.changed_text },
  DiffTextAdd = { bg = c.changed_text },
  Added = { fg = c.green },
  Removed = { fg = c.red },
  Changed = { fg = c.purple },

  -- Errors and warnings
  DiagnosticError = { fg = c.red },
  DiagnosticWarn = { fg = c.orange },
  DiagnosticInfo = { fg = c.blue },
  DiagnosticHint = { fg = c.purple },
  DiagnosticOk = { fg = c.green },
  DiagnosticVirtualTextError = { fg = c.red, bg = c.tint(c.red, 0.1) }, -- the message after the line
  DiagnosticVirtualTextWarn = { fg = c.orange, bg = c.tint(c.orange, 0.1) },
  DiagnosticVirtualTextInfo = { fg = c.blue, bg = c.tint(c.blue, 0.1) },
  DiagnosticVirtualTextHint = { fg = c.purple, bg = c.tint(c.purple, 0.1) },
  DiagnosticVirtualTextOk = { fg = c.green, bg = c.tint(c.green, 0.1) },
  DiagnosticDeprecated = { sp = c.red, strikethrough = true },
  DiagnosticUnnecessary = { fg = c.comment }, -- unused code
  DiagnosticUnderlineError = { sp = c.red, undercurl = true },
  DiagnosticUnderlineWarn = { sp = c.orange, undercurl = true },
  DiagnosticUnderlineInfo = { sp = c.blue, undercurl = true },
  DiagnosticUnderlineHint = { sp = c.purple, undercurl = true },
  DiagnosticUnderlineOk = { sp = c.green, undercurl = true },
  SpellBad = { sp = c.red, undercurl = true },
  SpellCap = { sp = c.orange, undercurl = true },
  SpellRare = { sp = c.purple, undercurl = true },
  SpellLocal = { sp = c.blue, undercurl = true },

  -- Code. Neovim's other groups for code link to these.
  Comment = { fg = c.comment, italic = true },
  Constant = { fg = c.purple },
  String = { fg = c.yellow },
  Identifier = { fg = c.orange },
  Function = { fg = c.green },
  Statement = { fg = c.red },
  Operator = { fg = c.red },
  PreProc = { fg = c.red },
  Type = { fg = c.blue },
  Special = { fg = c.blue },
  SpecialChar = { fg = c.purple },
  Delimiter = { fg = c.text },
  Tag = { fg = c.red },
  Error = { fg = c.black, bg = c.red, bold = true },
  Todo = { fg = c.yellow, bold = true },
  Underlined = { fg = c.blue, underline = true },

  -- Treesitter, which knows more about the code. Plain variables stay white, otherwise most code is orange.
  ["@variable"] = { fg = c.text },
  ["@variable.builtin"] = { fg = c.orange },
  ["@variable.builtin.object"] = { fg = c.blue, bold = true }, -- document, window
  ["@variable.parameter"] = { fg = c.orange },
  ["@variable.member"] = { fg = c.text },
  ["@property"] = { fg = c.text },
  ["@module"] = { fg = c.text },
  ["@constructor"] = { fg = c.green },
  ["@function.builtin"] = { fg = c.blue, bold = true },
  ["@type"] = { fg = c.green }, -- class names, so that they differ from the blue `class`
  ["@type.builtin"] = { fg = c.blue, bold = true },
  ["@keyword.function"] = { fg = c.blue }, -- def
  ["@keyword.type"] = { fg = c.blue }, -- class
  ["@keyword.modifier"] = { fg = c.blue }, -- static, public
  ["@keyword.storage"] = { fg = c.blue }, -- const, let, async (from our own queries/)
  ["@constant.builtin"] = { fg = c.purple }, -- None
  ["@constant.builtin.magic"] = { fg = c.blue, bold = true }, -- __name__
  ["@attribute"] = { fg = c.orange },
  ["@attribute.builtin"] = { fg = c.orange }, -- @property
  ["@label"] = { fg = c.green },
  ["@character"] = { fg = c.yellow },
  ["@character.special"] = { fg = c.purple },
  ["@punctuation.special"] = { fg = c.purple }, -- the { } inside f"{name}"
  ["@string.special"] = { fg = c.yellow },
  ["@string.special.symbol"] = { fg = c.purple },
  ["@string.special.url"] = { fg = c.yellow, underline = true },
  ["@string.documentation"] = { fg = c.comment, italic = true }, -- as in Sublime, docstrings look like comments
  ["@string.regexp"] = { fg = c.blue },
  ["@string.escape"] = { fg = c.purple },
  ["@tag"] = { fg = c.red },
  ["@tag.builtin"] = { fg = c.red },
  ["@tag.attribute"] = { fg = c.green },
  ["@tag.delimiter"] = { fg = c.text },
  ["@markup.heading"] = { fg = c.green, bold = true },
  ["@markup.heading.marker"] = { fg = c.blue, bold = true }, -- the # signs
  ["@markup.strong"] = { fg = c.green, bold = true },
  ["@markup.italic"] = { fg = c.green, italic = true },
  ["@markup.quote"] = { fg = c.yellow },
  ["@markup.raw"] = { fg = c.red },
  ["@markup.list"] = { fg = c.yellow },
  ["@markup.list.checked"] = { fg = c.green },
  ["@markup.list.unchecked"] = { fg = c.comment },
  ["@markup.link"] = { fg = c.text }, -- the brackets
  ["@markup.link.label"] = { fg = c.yellow },
  ["@markup.link.url"] = { fg = c.blue, underline = true },
  ["@comment.error"] = { fg = c.black, bg = c.red, bold = true }, -- FIXME
  ["@comment.todo"] = { fg = c.red, bold = true },
  ["@comment.warning"] = { fg = c.orange, bold = true },
  ["@comment.note"] = { fg = c.blue, bold = true },

  -- What a language server knows about the code
  LspReferenceText = { bg = c.reference }, -- other uses of the name under the cursor
  LspReferenceRead = { bg = c.reference },
  LspReferenceWrite = { bg = c.reference, underline = true },
  LspSignatureActiveParameter = { fg = c.orange, bold = true },
  LspInlayHint = { fg = c.comment, bg = c.gutter },
  LspCodeLens = { fg = c.comment },
  ["@lsp.type.boolean"] = { link = "@boolean" },
  ["@lsp.type.builtinType"] = { link = "@type.builtin" },
  ["@lsp.type.escapeSequence"] = { link = "@string.escape" },
  ["@lsp.type.modifier"] = { link = "@keyword.modifier" },
  ["@lsp.type.selfKeyword"] = { link = "@variable.builtin" },
  ["@lsp.type.selfParameter"] = { link = "@variable.builtin" },
  ["@lsp.type.selfTypeKeyword"] = { link = "@variable.builtin" },
  ["@lsp.type.typeAlias"] = { link = "@type" },
  ["@lsp.type.unresolvedReference"] = { sp = c.red, undercurl = true },
  ["@lsp.typemod.class.defaultLibrary"] = { link = "@type.builtin" },
  ["@lsp.typemod.enum.defaultLibrary"] = { link = "@type.builtin" },
  ["@lsp.typemod.enumMember.defaultLibrary"] = { link = "@constant.builtin" },
  ["@lsp.typemod.function.defaultLibrary"] = { link = "@function.builtin" },
  ["@lsp.typemod.method.defaultLibrary"] = { link = "@function.builtin" },
  ["@lsp.typemod.type.defaultLibrary"] = { link = "@type.builtin" },
  ["@lsp.typemod.variable.callable"] = { link = "@function" },
  ["@lsp.typemod.variable.defaultLibrary"] = { link = "@variable.builtin" },
  ["@lsp.typemod.variable.static"] = { link = "@constant" },

  -- Files with diffs
  ["@diff.plus"] = { fg = c.green },
  ["@diff.minus"] = { fg = c.red },
  ["@diff.delta"] = { fg = c.purple },
  ["@function.diff"] = { fg = c.blue, bold = true }, -- diff --git
  ["@variable.parameter.diff"] = { fg = c.blue },
  ["@string.special.path.diff"] = { fg = c.text },
  ["@label.diff"] = { fg = c.blue }, -- new file mode
  ["@attribute.diff"] = { fg = c.purple }, -- @@ -1,4 +1,4 @@
  ["@keyword.diff"] = { fg = c.comment }, -- index 83db48f..bf269f4
  ["@constant.diff"] = { fg = c.comment },
  ["@number.diff"] = { fg = c.comment },
  diffAdded = { fg = c.green },
  diffRemoved = { fg = c.red },
  diffChanged = { fg = c.purple },
  diffFile = { fg = c.blue },
  diffIndexLine = { fg = c.comment },
  diffLine = { fg = c.purple },

  -- Plugins that draw in the editor
  GitSignsAdd = { fg = c.green, bg = c.gutter },
  GitSignsChange = { fg = c.purple, bg = c.gutter },
  GitSignsDelete = { fg = c.red, bg = c.gutter },
  BlinkCmpGhostText = { fg = c.comment },
  SnacksIndent = { fg = c.current_line, nocombine = true },
  SnacksIndentScope = { fg = c.line_number, nocombine = true },
  debugBreakpoint = { fg = c.red, bg = c.gutter },
  debugPC = { bg = c.changed },
  DapStoppedLine = { bg = c.changed },
}

-- Details of single languages
groups["@property.json"] = { fg = c.yellow }
groups["@constructor.lua"] = { fg = c.text } -- the { } of tables
groups["@module.cpp"] = { fg = c.green } -- std::
groups["@lsp.type.namespace.cpp"] = { fg = c.green }
groups["@function.macro.python"] = { fg = c.blue } -- !r in f"{name!r}"
groups["@constant.html"] = { fg = c.red } -- <!DOCTYPE html>
groups["@markup.heading.html"] = { fg = c.text, bold = true } -- <title>
groups["@markup.link.label.html"] = { fg = c.text }
groups["@markup.strong.html"] = { fg = c.text, bold = true }
groups["@markup.italic.html"] = { fg = c.text, italic = true }
groups["@markup.heading.markdown"] = { fg = c.text, bold = true } -- the first row of a table
groups["@punctuation.special.markdown"] = { fg = c.comment } -- lines of tables, and ---
groups["@label.markdown"] = { fg = c.comment } -- the language after ```
groups["@punctuation.delimiter.comment"] = { fg = c.comment, italic = true } -- the colon of TODO:
groups["@punctuation.bracket.comment"] = { fg = c.comment, italic = true }
groups["@string.special.url.comment"] = { fg = c.comment, underline = true }
for level = 1, 6 do
  groups["@markup.heading." .. level .. ".html"] = { fg = c.text, bold = true }
end
for _, language in ipairs { "python", "bash" } do
  groups["@keyword.directive." .. language] = { fg = c.comment, italic = true } -- #!/bin/bash
end
for _, language in ipairs { "css", "scss" } do
  groups["@type." .. language] = { fg = c.green } -- .class
  groups["@constant." .. language] = { fg = c.green } -- #id
  groups["@constant.value." .. language] = { fg = c.purple } -- auto
  groups["@attribute." .. language] = { fg = c.green } -- :hover
  groups["@attribute.element." .. language] = { fg = c.yellow } -- ::before
  groups["@property." .. language] = { fg = c.blue } -- color:
  groups["@variable." .. language] = { fg = c.orange } -- --main-color
  groups["@function." .. language] = { fg = c.blue, bold = true } -- url()
  groups["@keyword.modifier." .. language] = { fg = c.red } -- !important
end

-- From the Vim version: YAML, and names that Neovim uses for files without treesitter
groups["@property.yaml"] = { fg = c.green }
groups["@label.yaml"] = { fg = c.orange } -- &anchor and *alias
local without_treesitter = {
  [c.text] = { "htmlTag", "htmlEndTag", "javaScriptBraces", "cssBraces" },
  [c.red] = { "htmlTagName", "htmlSpecialTagName", "cssTagName", "cssAtRule", "cssUnitDecorators" },
  [c.green] = {
    "htmlArg",
    "cssClassName",
    "cssIdentifier",
    "cssPseudoClassId",
    "yamlBlockMappingKey",
    "yamlFlowMappingKey",
  },
  [c.blue] = { "javaScriptFunction", "javaScriptIdentifier", "cssProp", "cssFunctionName" },
  [c.yellow] = { "jsonKeyword" },
  [c.purple] = { "htmlSpecialChar", "cssColor", "cssValueLength", "cssCommonAttr" },
  [c.orange] = { "yamlAnchor", "yamlAlias", "cssCustomProp" },
}
for color, names in pairs(without_treesitter) do
  for _, name in ipairs(names) do
    groups[name] = { fg = color }
  end
end

for _, list in ipairs { groups, require "user.brogrammer_interface" } do
  for group, colors in pairs(list) do
    vim.api.nvim_set_hl(0, group, colors)
  end
end

-- The 16 colors of terminals inside Neovim
-- stylua: ignore
local terminal_colors = {
  c.gutter, c.red, c.green, c.yellow, c.blue, c.purple, c.blue, c.text,
  c.comment, c.red, c.green, c.yellow, c.blue, c.purple, c.blue, c.white,
}
for index, color in ipairs(terminal_colors) do
  vim.g["terminal_color_" .. index - 1] = color
end
