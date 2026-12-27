-- Descriptions for keys that have none, or that only show code such as ":cnext". They change nothing about the keys.
-- init.lua loads this before keybinds.lua, so the text of every other mapping wins over the one here.
-- Neovim's own list of its keys is in :help index.

local M = {}

local normal, normal_visual = "n", { "n", "x" }
local motion = { "n", "x", "o" }

-- Neovim's keys that are no mappings, so which-key cannot find them. For example gI goes to the implementation where a language server is running.
local built_in = {
  [normal] = {
    -- g
    ["g&"] = "Repeat last :s on all lines",
    ["g+"] = "Go to newer text state",
    ["g-"] = "Go to older text state",
    ["g8"] = "Show bytes of character",
    ["g<"] = "Show last output again",
    ["g<C-]>"] = "Go to tag, or choose one",
    ["g<C-g>"] = "Count words, lines and bytes",
    ["g<C-h>"] = "Start Select mode, block",
    ["g<Tab>"] = "Go to last used tab",
    ["g??"] = "Rot13 line",
    ["gD"] = "Go to first use in file",
    ["gF"] = "Go to file and line under cursor",
    ["gH"] = "Start Select mode, lines",
    ["gI"] = "Insert in the first column",
    ["gQ"] = "Restore last extra cursors",
    ["gR"] = "Overwrite text, tabs as spaces",
    ["ga"] = "Show code of character",
    ["gd"] = "Go to first use in function",
    ["gh"] = "Start Select mode",
    ["gs"] = "Sleep for a second",
    -- z
    ["z+"] = "Next screen, top line",
    ["z-"] = "Bottom this line, to its start",
    ["z."] = "Center this line, to its start",
    ["z<Left>"] = "Scroll left",
    ["z<Right>"] = "Scroll right",
    ["z^"] = "Previous screen, bottom line",
    ["zF"] = "Create fold for lines",
    ["zG"] = "Accept word until Neovim closes",
    ["zN"] = "Switch folds on",
    ["zP"] = "Paste block before, no extra spaces",
    ["zW"] = "Mark word as bad until Neovim closes",
    ["zX"] = "Update folds, close all others",
    ["zh"] = "Scroll left",
    ["zl"] = "Scroll right",
    ["zn"] = "Switch folds off",
    ["zp"] = "Paste block, no extra spaces",
    ["zug"] = "Undo zg",
    ["zuG"] = "Undo zG",
    ["zuw"] = "Undo zw",
    ["zuW"] = "Undo zW",
    ["zq"] = "Place extra cursors by a motion",
    -- [ and ]
    ["[<C-d>"] = "Go to first #define of word",
    ["[<C-i>"] = "Go to first line with word",
    ["[I"] = "List all lines with word",
    ["[P"] = "Paste before, fix indent",
    ["[f"] = "Go to file under cursor",
    ["[i"] = "Show first line with word",
    ["[p"] = "Paste before, fix indent",
    ["]<C-d>"] = "Go to next #define of word",
    ["]<C-i>"] = "Go to next line with word",
    ["]I"] = "List next lines with word",
    ["]P"] = "Paste before, fix indent",
    ["]f"] = "Go to file under cursor",
    ["]i"] = "Show next line with word",
    ["]p"] = "Paste after, fix indent",
  },
  [normal_visual] = {
    ["g<C-a>"] = "Count up at each cursor or line",
    ["g?"] = "Rot13",
    ["g@"] = "Run own operator",
    ["gJ"] = "Join lines without a space",
    ["gP"] = "Paste before, cursor after it",
    ["gV"] = "Keep selection off in mappings",
    ["g]"] = "Choose from tags",
    ["gp"] = "Paste after, cursor after it",
    ["gq"] = "Wrap lines to text width",
    ["gw"] = "Wrap lines, cursor stays",
    ["zy"] = "Copy block, no extra spaces",
    -- Ctrl+W
    ["<C-w>P"] = "Go to preview window",
    ["<C-w>R"] = "Rotate windows up",
    ["<C-w>W"] = "Go to previous window in order",
    ["<C-w>]"] = "Open tag in a split",
    ["<C-w>^"] = "Open last file in a split",
    ["<C-w>b"] = "Go to bottom window",
    ["<C-w>c"] = "Close window",
    ["<C-w>f"] = "Open file under cursor in a split",
    ["<C-w>F"] = "Open file and line in a split",
    ["<C-w>g<C-]>"] = "Open tag in a split, or choose one",
    ["<C-w>g<Tab>"] = "Go to last used tab",
    ["<C-w>gF"] = "Open file and line in a new tab",
    ["<C-w>gT"] = "Go to previous tab page",
    ["<C-w>g]"] = "Choose from tags, in a split",
    ["<C-w>gf"] = "Open file in a new tab",
    ["<C-w>gt"] = "Go to next tab page",
    ["<C-w>g}"] = "Preview tag, or choose one",
    ["<C-w>i"] = "Open first line with word in a split",
    ["<C-w>n"] = "New empty window",
    ["<C-w>p"] = "Go to window from before",
    ["<C-w>r"] = "Rotate windows down",
    ["<C-w>t"] = "Go to top window",
    ["<C-w>z"] = "Close preview window",
    ["<C-w>}"] = "Preview tag",
  },
  [motion] = {
    ["g#"] = "Previous match, also inside words",
    ["g$"] = "End of screen line",
    ["g'"] = "Go to mark's line, no jump saved",
    ["g*"] = "Next match, also inside words",
    ["g0"] = "Start of screen line",
    ["g<Down>"] = "Down one screen line",
    ["g<End>"] = "Last character of screen line",
    ["g<Home>"] = "Start of screen line",
    ["g<Up>"] = "Up one screen line",
    ["gE"] = "Prev end of WORD",
    ["gM"] = "Middle of the text line",
    ["g^"] = "Start of screen line (non ws)",
    ["g_"] = "Last character of line (non ws)",
    ["g`"] = "Go to mark, no jump saved",
    ["gj"] = "Down one screen line",
    ["gk"] = "Up one screen line",
    ["gm"] = "Middle of the screen line",
    ["go"] = "Go to byte in file",
    ["zj"] = "Next fold",
    ["zk"] = "End of previous fold",
    ["[#"] = "Previous unmatched #if",
    ["['"] = "Line of previous mark",
    ["[*"] = "Previous comment start, /*",
    ["[/"] = "Previous comment start, /*",
    ["[C"] = "Previous extra cursor",
    ["[["] = "Previous section",
    ["[]"] = "End of previous section",
    ["[`"] = "Previous mark",
    ["[c"] = "Previous difference (in a diff)",
    ["[z"] = "Start of this fold",
    ["]#"] = "Next unmatched #endif",
    ["]'"] = "Line of next mark",
    ["])"] = "Next )",
    ["]*"] = "Next comment end, */",
    ["]/"] = "Next comment end, */",
    ["]C"] = "Next extra cursor",
    ["]["] = "Next section end",
    ["]]"] = "Next section",
    ["]`"] = "Next mark",
    ["]c"] = "Next difference (in a diff)",
    ["]z"] = "End of this fold",
    ["]}"] = "Next }",
  },
}

-- Neovim's mappings and those of its plugins
local clearer = {
  [normal] = {
    ["&"] = "Repeat last :s, with its options",
    ["Y"] = "Copy to end of line",
    ["g,"] = "Go to newer change in file",
    ["g;"] = "Go to older change in file",
    ["[d"] = "Previous error or warning",
    ["]d"] = "Next error or warning",
    ["[D"] = "First error or warning",
    ["]D"] = "Last error or warning",
    ["<C-w>d"] = "Full error message",
    ["<C-w><C-d>"] = "Full error message",
    ["gO"] = "List of functions and classes",
    ["grn"] = "Rename, without a preview",
    ["grr"] = "Where it is used, as a list",
    ["gri"] = "Go to implementation",
    ["grt"] = "Go to the type",
    ["grx"] = "Run action shown in the code",
    ["[a"] = "Previous file of :args",
    ["]a"] = "Next file of :args",
    ["[A"] = "First file of :args",
    ["]A"] = "Last file of :args",
    ["[b"] = "Previous open file",
    ["]b"] = "Next open file",
    ["[B"] = "First open file",
    ["]B"] = "Last open file",
    ["[l"] = "Previous in location list",
    ["]l"] = "Next in location list",
    ["[L"] = "First in location list",
    ["]L"] = "Last in location list",
    ["[<C-l>"] = "Previous file in location list",
    ["]<C-l>"] = "Next file in location list",
    ["[q"] = "Previous in quickfix list",
    ["]q"] = "Next in quickfix list",
    ["[Q"] = "First in quickfix list",
    ["]Q"] = "Last in quickfix list",
    ["[<C-q>"] = "Previous file in quickfix list",
    ["]<C-q>"] = "Next file in quickfix list",
    ["[t"] = "Previous match of tag",
    ["]t"] = "Next match of tag",
    ["[T"] = "First match of tag",
    ["]T"] = "Last match of tag",
    ["[<C-t>"] = "Previous match of tag, in preview",
    ["]<C-t>"] = "Next match of tag, in preview",
  },
  [normal_visual] = {
    ["gra"] = "Suggested fixes",
    ["gx"] = "Open file or link with system app",
  },
  x = {
    ["*"] = "Next match of selection",
    ["#"] = "Previous match of selection",
    ["@"] = "Run macro on each line",
    ["a%"] = "Around matching pair",
  },
  [motion] = {
    ["%"] = "Matching bracket or tag",
    ["g%"] = "Matching bracket or tag, backwards",
    ["[%"] = "Start of surrounding pair",
    ["]%"] = "End of surrounding pair",
  },
  i = {
    ["<C-w>"] = "Delete word before cursor",
    ["<C-u>"] = "Delete to start of line",
    ["<Tab>"] = "Accept suggestion, next field, or indent",
    ["<S-Tab>"] = "Previous field",
  },
  s = {
    ["<Tab>"] = "Next field, or a tab",
    ["<S-Tab>"] = "Previous field",
  },
}

M.groups = {
  { "<Leader>", group = "Own keys", mode = normal_visual },
  { '"', group = "Registers", mode = "s" },
  { '"+', group = "Clipboard", mode = { "n", "x", "s" } },
  { "g", group = "Go to and more", mode = motion },
  { "gr", group = "Language server", mode = normal_visual },
  { "z", group = "Folds, scroll, spelling", mode = motion },
  { "zu", group = "Undo a spelling mark" },
  { "[", group = "Previous", mode = motion },
  { "]", group = "Next", mode = motion },
  { "<C-w>g", group = "Tabs and tags", mode = normal_visual },
}

-- For which-key, which uses these only for keys without a text of their own ("preset")
function M.spec()
  local spec = vim.deepcopy(M.groups)
  for _, keys_by_mode in ipairs { built_in, clearer } do
    for mode, keys in pairs(keys_by_mode) do
      for key, description in pairs(keys) do
        table.insert(spec, { key, desc = description, mode = mode, preset = true })
      end
    end
  end
  return spec
end

-- Gives Neovim's own mappings, which exist before any config, their new text
function M.setup()
  for modes, keys in pairs(clearer) do
    for _, mode in ipairs(type(modes) == "table" and modes or { modes }) do
      for key, description in pairs(keys) do
        local mapping = vim.fn.maparg(key, mode, false, true)
        if mapping.lhs then
          mapping.desc = description
          vim.fn.mapset(mode, false, mapping)
        end
      end
    end
  end
end

return M
