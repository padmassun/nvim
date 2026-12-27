# Cheat sheet

Learn one block at a time, from the top, and go on when you no longer think about its keys. `Space` and waiting shows
the rest. **●** marks a key of this config: it is missing or does something else in a Neovim or Vim without it.

## How to read the keys

Vim keys are short sentences: what to do, how much, to what. `ciw` is **c**hange **i**nner **w**ord. Learn the letters,
not the combinations: every new letter works with all those you know.

| What to do | How much | To what |
|---|---|---|
| **c** change (delete and type) | **i** inner: only the content | **w** word |
| **d** delete | **a** around: also the space, quotes or brackets | **p** paragraph, **s** sentence |
| **y** yank (copy) | **t** till: from here up to a character | **t** tag of HTML |
| **v** visual (select, to look first) | **f** find: the same, with that character | `"` `'` `(` `[` `{` what they enclose |

With `i` and `a`, the cursor can be anywhere in the word or the brackets. Everything else starts at the cursor.

| Level | Keys | Read it as | Example (the cursor is on the `n` of `name`) |
|---|---|---|---|
| 1 | `dw` | **d**elete to the next **w**ord | `my_name = 1` → `my_= 1` |
| 1 | `d$` | **d**elete to the end of the line | `my_name = 1` → `my_` |
| 2 | `ciw` | **c**hange **i**nner **w**ord | `my_name = 1` → `▏ = 1` |
| 2 | `daw` | **d**elete **a**round **w**ord, with its space | `the name here` → `the here` |
| 3 | `ci"` | **c**hange **i**nner quotes | `print("a name")` → `print("▏")` |
| 3 | `da(` | **d**elete **a**round brackets | `print(name)` → `print` |
| 3 | `cit` | **c**hange **i**nner **t**ag | `<b>name</b>` → `<b>▏</b>` |
| 4 | `ct,` | **c**hange **t**ill the comma | `(name=1, b)` → `(▏, b)` |
| 4 | `df,` | **d**elete, **f**ind the comma, with it | `(name=1, b)` → `( b)` |
| 5 | `d2w` | **d**elete **2** **w**ords | `name of file` → `file` |
| 5 | `c2i(` | **c**hange **i**nner brackets, **2** levels out | `f(a, g(name))` → `f(▏)` |
| 6 | `gUiw` | **g**o **U**ppercase, **i**nner **w**ord (`gu` for lowercase) | `name = 1` → `NAME = 1` |
| 6 | `d/file` `Enter` | **d**elete up to the next match of a search | `name of file` → `file` |
| 7 | `*`, `cgn`, type, `jk`, then `.` | **c**hange the **n**ext match. Each `.` changes one more | Rename a word one by one |

`▏` is where you type. The same key twice means the whole line: `dd`, `cc`, `yy`. For a start, `ciw`, `ci"` and `.` are
worth the most.

## 1. Move

| Key | What it does |
|---|---|
| `w` `b` `e` | Next word, back a word, end of word |
| `0` `^` `$` | Start of line, first letter, end of line |
| `f` + letter, then `;` | To that letter in this line, and to the next one |
| `5j` `12k` | Down 5, up 12: read the number beside the line |
| `gg` `G` `Ctrl+D` `Ctrl+U` | Top, bottom, half a page down, up |
| `/text` `Enter`, `n` `N` | Search, next, previous |
| `*` | Next use of the word under the cursor |
| `Ctrl+O` `Ctrl+I` | Back to where you were, forward again |

## 2. Change: an action and a place

Put them together: `d` + `iw` deletes a word, `c` + `i"` replaces what is in the quotes. Any action works with any
place, and with the moves above, as in `d$`.

| Action | | Place | |
|---|---|---|---|
| `d` **●** | Delete (does not change what you copied) | `iw` | This word |
| `c` | Delete and type (does replace what you copied) | `i"` `i(` `i{` | Inside the quotes or brackets |
| `y` | Copy | `a"` `a(` `a{` | The same, with the quotes or brackets |
| `gc` | Comment on or off | `ip` | This paragraph |
| `>` `<` | Indent, unindent | `it` | Inside this HTML tag |

| Key | What it does |
|---|---|
| `dd` `cc` `yy` `gcc` | The action for the whole line |
| `.` | The last change again. With `n`: search, change, `n` `.` `n` `.` |
| `i` `a` `o` `O` | Type before, after, on a new line below, above |
| `jk` **●** | Leave insert mode |
| `u` `Ctrl+R` | Undo, redo |
| `p` | Paste |
| `x` `XX` **●** | Cut a character or the selection, cut the line. `X` + place cuts that |
| `V`, then `Alt+D` `Alt+E` **●** | Select lines, move them down, up |

## 3. Files and windows ●

| Key | What it does |
|---|---|
| `Space f f`, `Space f w` | Open a file, search text in all files |
| `Space h a`, `Space 1` to `4` | Pin this file, go to a pinned one |
| `Alt+,` `Alt+.` | Previous, next open file |
| `Ctrl+H/J/K/L` | Window to the left, below, above, right |
| `Space e`, `Space o` | File tree, go there and back |
| `Ctrl+S`, `Space c`, `Space q` | Save, close file, close window |

## 4. Code ●

| Key | What it does |
|---|---|
| `gd`, then `Ctrl+O` | Go to the definition, and back |
| `K` | Documentation |
| `Space l R`, `Space l r` | All uses, rename |
| `]e` `[e` | Next, previous error |
| `Space l f` | Format |
| `Ctrl+B` | Run this Python file (in tmux: press it twice) |

## 5. Git and Claude ●

| Key | What it does |
|---|---|
| `]g` `[g`, `Space g p`, `Space g r` | Next, previous change, look at it, undo it |
| `Space g g` | lazygit |
| `Ctrl+G` | Claude |
| `Space a s`, `Space a l` | Send this line or selection, review what Claude changed |

## On a server without this config

- `d` also copies, so `p` pastes what you deleted last. `"0p` pastes what you copied.
- `x` cuts one character, but not to the system clipboard. `X` deletes the character before the cursor.
- `Ctrl+W` and then `h` `j` `k` `l` goes to another window. `Ctrl+L` only draws the screen again.
- `Esc` instead of `jk`, and `:w` instead of `Ctrl+S`.
