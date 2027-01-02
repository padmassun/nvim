# NeoVim for Python Web Development & Software Development Setup Guide

## Tools to install first

Install the tools before the first start of Neovim. The first sections are for Ubuntu / WSL (x86_64); on Windows,
use the [Windows tools](#windows-tools) section instead.

| Tool | Needed for | Required |
|---|---|---|
| Neovim 0.13 | The editor | Yes |
| git, curl, unzip, tar | Downloading plugins and Mason packages | Yes (Windows: only git) |
| gcc | Building treesitter parsers (code colors and folds) | Yes |
| ripgrep (`rg`) | Searching in files (`<Leader>fw`) | Yes |
| Python 3 with venv and pip | Mason's Python tools (basedpyright, black, isort) | Yes |
| Node.js 24 or newer | HTML, CSS, JSON and TypeScript language servers, prettier | Yes |
| djhtml | Correcting the indentation of Django templates with the format key | Optional |
| Nerd Font | Icons | Yes |
| xsel | Sharing the clipboard with the system | Yes (not on Windows) |
| lazygit | Git window (`<Leader>gg`) | Optional |
| tmux 3.3 or newer | Several projects side by side, one Claude for all of them (not on Windows) | Optional |
| Claude Code | AI assistant (`<C-g>`, `<Leader>a`) | Optional |

The language servers, the formatters and tree-sitter are installed by Mason inside Neovim, at the first start.

### Ubuntu packages

```sh
sudo apt update
sudo apt install git curl unzip tar xz-utils gcc ripgrep xsel python3 python3-venv python3-pip
```

### Neovim

```sh
cd /tmp
curl -fLO https://github.com/neovim/neovim/releases/download/v0.13.0/nvim-linux-x86_64.tar.gz
sudo rm -rf /opt/nvim-linux-x86_64
sudo tar -C /opt -xzf nvim-linux-x86_64.tar.gz
echo 'export PATH="$PATH:/opt/nvim-linux-x86_64/bin"' >> ~/.bashrc
```

Open a new terminal and check with `nvim --version`. For other systems, see
https://github.com/neovim/neovim/blob/master/INSTALL.md

### Node.js

Ubuntu 22.04 ships Node 12, which is too old: the language servers stop with an "exit code 1" message.
Install a newer version in the home folder. `init.lua` puts `~/.local/opt/node/bin` first in the `PATH`
inside Neovim only, so the system's Node is not changed.

```sh
cd /tmp && \
curl -fLO https://nodejs.org/dist/v24.24.0/node-v24.24.0-linux-x64.tar.xz && \
echo "e18f625c59096773a08eabc889e41a9b44a265478ca3ad36441b66f8216dde17  node-v24.24.0-linux-x64.tar.xz" | sha256sum -c && \
mkdir -p ~/.local/opt/node && \
tar -xJf node-v24.24.0-linux-x64.tar.xz -C ~/.local/opt/node --strip-components=1
```

Check with `~/.local/opt/node/bin/node --version`.

### djhtml

```sh
python3 -m venv ~/.local/opt/djhtml && \
~/.local/opt/djhtml/bin/pip install djhtml==3.0.11
```

Check with `~/.local/opt/djhtml/bin/djhtml --version`.

### lazygit

```sh
cd /tmp && \
curl -fLO https://github.com/jesseduffield/lazygit/releases/download/v0.68.0/lazygit_0.68.0_linux_x86_64.tar.gz && \
curl -fsSL https://github.com/jesseduffield/lazygit/releases/download/v0.68.0/checksums.txt | \
  sha256sum -c --ignore-missing && \
tar -xzf lazygit_0.68.0_linux_x86_64.tar.gz lazygit && \
sudo install lazygit /usr/local/bin/
```

Check with `lazygit --version`.

### Windows tools

For Windows 10 and 11, in PowerShell. If `winget` is missing, install "App Installer" from the Microsoft Store.

```powershell
winget install --exact --id Neovim.Neovim
winget install --exact --id Git.Git
winget install --exact --id BurntSushi.ripgrep.MSVC
winget install --exact --id BrechtSanders.WinLibs.POSIX.UCRT
winget install --exact --id Python.Python.3.13
winget install --exact --id OpenJS.NodeJS.LTS
```

Optional: lazygit, and a Nerd Font (or see "Nerd Font" below).

```powershell
winget install --exact --id JesseDuffield.lazygit
winget install --exact --id DEVCOM.JetBrainsMonoNerdFont
```

Open a new terminal, so that it finds the new programs, and check them:

```powershell
nvim --version
git --version
rg --version
gcc --version
python --version
node --version
```

If `python` opens the Microsoft Store, turn off its aliases in the Windows settings, under "App execution aliases".

djhtml (optional, for Django templates):

```powershell
python -m venv "$HOME\.local\opt\djhtml"
& "$HOME\.local\opt\djhtml\Scripts\python.exe" -m pip install djhtml==3.0.11
```

Check with `& "$HOME\.local\opt\djhtml\Scripts\djhtml.exe" --version`.

### Claude Code

Linux, WSL and macOS:

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

Windows:

```powershell
winget install --exact --id Anthropic.ClaudeCode
```

Run `claude` once in a terminal to sign in.

Then, after cloning this config (see "Install this config"), connect the two.

Linux, WSL and macOS:

```sh
python3 "${XDG_CONFIG_HOME:-$HOME/.config}/nvim/claude/setup_claude.py"
```

Windows, in PowerShell (Python 3.10 or newer):

```powershell
python "$env:LOCALAPPDATA\nvim\claude\setup_claude.py"
```

It can be run again at any time. It keeps the settings that are already in `~/.claude/settings.json`, makes a
backup before a change, and adds:

- The hook `record_original.py`: keeps a copy of each file before Claude first edits it, in
  `~/.cache/claude-changes`. The review list (`<Leader>al`) needs it, and also works in folders without git.
- The hook `record_shell_changes.py`: finds files that Claude changes through shell commands. It keeps a copy
  of the project folder in `~/.cache/claude-snapshots`, without files over 2 MB, logs, `.git`, `node_modules`
  and Python environments. It does nothing in folders with more than 50,000 files or 1 GB. In a folder with
  several Git repositories, that limit counts for each of them, and files that Git ignores are left out.
- The hook `record_plan.py`: saves a version of Claude's plan before each question, in `~/.cache/claude-plans`, for `<Leader>ap`.
  A plan with the line ``**Copy:** `~/project/plans/name.md` `` is also written to that file; `plans/subject/name.md` works too.
- The hook `notify.py`: a desktop notification and the terminal bell when Claude is done or waits for an answer
  (see "Notifications" below).
- The status line `statusline.py`: model, context and usage limits, in Claude and in Neovim's status line.
- If not set yet: the dark theme, no spinner tips, and the `acceptEdits` permission mode, in which Claude edits
  files without asking, in every project. Change `DEFAULTS` in `setup_claude.py` if you do not want this.
- The command `claude-review` in `~/.local/bin` (on Windows `claude-review.cmd`): the same review in a terminal,
  without Neovim. Run it in the project folder (`claude-review --help` lists the commands). The script tells you
  when that folder is not in your `PATH` yet.

On Windows, `~` is your user folder (`%USERPROFILE%`). Run the script again if you move or replace Python, because
the hooks there use its full path.

To also list shell command changes in folders outside the one Claude was started in, put them in
`~/.claude/review-folders`, one per line:

```
~/.config/nvim
```

To leave out folders with logs or other data, put them in `~/.claude/review-skip-folders`, one per line. A name
counts for every folder with that name, and a full path only for that one. A full path can also be that of a file, such
as one with a password, so that no copy of it is kept:

```
logs
~/projects/shop/var
~/projects/shop/.env
```

This is only about changes by shell commands and the Git changes of `<Leader>ag`. A file that Claude edits with its
own tools is always listed.

When Claude starts in a folder that is not on the first list, `check_folder.py` shows a warning with the command that
adds it. Run the setup script again to install this on a computer that was set up earlier.

Both hooks delete copies that were not used for 14 days.

#### Notifications

You get a notification each time Claude finishes a reply, and when it needs a permission or an answer.

| Where | What you get |
|---|---|
| Linux | A desktop notification and the terminal bell. Needs `notify-send` (`sudo apt install libnotify-bin`) |
| WSL and Windows | A Windows notification and the terminal bell. Nothing to install, and no admin rights needed |
| tmux | `!` on the window, and its name in the notification: `Claude is done: shop (tmux work:2)` |

Without a way to show a desktop notification, for example over SSH or where PowerShell is restricted, only the bell
is left.

To set it up on a computer that already has this config:

1. Pull the changes, and run the setup script above again.
2. In a running tmux, load the settings again: `tmux source-file ~/.tmux.conf` (see "tmux" below).
3. Restart the Claude sessions that do not notify you.

For only the bell, set `CLAUDE_NOTIFY` to `bell` in `~/.claude/settings.json`. For nothing at all, set it to `off`:

```json
{
  "env": { "CLAUDE_NOTIFY": "bell" }
}
```

#### Private settings

This repository is public. Keep tokens, MCP servers, work hooks and folder names out of it: they belong in
`~/.claude/settings.json` and `~/.claude.json` on each computer, and the setup script never copies them here.
The two lists above are also only on your computer.

### tmux

For Linux and WSL (`sudo apt install tmux`). Keep your own `~/.tmux.conf`, and make this its first line, so that
your settings win where they differ:

```
source-file -q ~/.config/nvim/terminal/tmux.conf
```

Load it in a running tmux with `tmux source-file ~/.tmux.conf`. If a script starts tmux with `-f`, put the line in
that file. On WSL, use Windows Terminal: it puts what you copy in tmux on the Windows clipboard.

### Nerd Font

Download a font from https://www.nerdfonts.com/font-downloads (for example UbuntuMono or CaskaydiaCove),
install it, and select it in the terminal. On WSL, install it in Windows. In Windows Terminal, select it
under Settings > Profiles > Defaults > Appearance.

## Keys

Press `Space` and wait: a list shows the keys that can follow, with what they do. `Ctrl+D` and `Ctrl+U` scroll it. It
also works after `g`, `z`, `[`, `]` and `Ctrl+W`. `<Leader>` below is `Space`.

The letter after `<Leader>` says what the keys are for: **a** is for *A*I (Claude), **f** for *F*ind, **g** for *G*it,
**h** for *H*arpoon (pinned files), **l** for *L*anguage (code), **t** for *T*erminal and **u** for *U*I (switches).

| Key | What it does |
|---|---|
| `<Leader>ff`, `<Leader>fw` | Open a file, search text in all files |
| `<Leader>fa` | Open a file of this Neovim config, from any folder |
| `<Leader>fc`, `<Leader>f` `Enter` | Search the word under the cursor or the selection, open the last search again |
| `<Leader>fh`, `<Leader>fk`, `<Leader>fu` | Search the help, the keys, the undo history |
| `<Leader>ls` | List the functions and classes of this file |
| `<Leader>fT`, `]T`, `[T` | List the comments with `TODO:`, `FIXME:`, `NOTE:` and such, go to the next, previous one |
| `<Leader>ha`, `<Leader>1` to `4` | Pin this file, go to a pinned file |
| `<Leader>hh`, `<Leader>fb` | List the pinned and open files. `a` or `p` pins or unpins, `d` closes a file, `J` and `K` move a pinned one |
| `/`, `Tab`, `?` in that list, in Claude's lists and in the rename preview | Search in it, go to the preview and back, show its keys |
| `<Leader>e`, `<Leader>o` | Show or hide the file tree, go there and back. In it, `p` pins or unpins a file, `y` or `x` and then `v` copies or moves one. A pin and a book at the right show that a file is pinned and open, and a folder has a pin when a pinned file is in it |
| `Alt+,`, `Alt+.` | Previous, next open file |
| `Ctrl+H/J/K/L`, `Shift+Tab` | Go to the window in that direction, to the next window |
| `<Leader>w` or `Ctrl+W` `Space`, `w` in the file tree | Show a letter on each window, to go to one, or to open the file in one |
| `Ctrl+S` | Save |
| `<Leader>c`, `<Leader>q`, `<Leader>Q` | Close the file, the window, Neovim |
| `gd`, `gy`, `gI`, `<Leader>lR` | Go to the definition, the type, the implementation, all uses |
| `<Leader>ll` | Show the code of the function or class under the cursor in a popup like that of `K`. `<Leader>ll` again goes into it to scroll, `q` closes it there |
| `<Leader>lr`, `<Leader>la`, `K` | Rename with a preview, suggested fixes, documentation. A click on a name also shows its documentation |
| `<Leader>lf`, `Ctrl+Shift+I` | Format the file or the selection. Closed folds stay closed. Nothing is formatted on save |
| `<Leader>tt` | Show or hide a terminal. `Esc` or `jk` leaves typing mode |
| `Ctrl+B`, `<Leader>tc` | Save and run the Python file, or copy the command that runs it |
| `]g`, `[g`, `<Leader>gp`, `<Leader>gr` | Next and previous Git change, preview it, undo it |
| `]]`, `[[`, `]m`, `[m` in Python | Next, previous `def` or `class`; with `m` only those that are not indented. The other way around than in Neovim (`after/ftplugin/python.lua`) |
| `]r`, `[r` | Next, previous use of the word under the cursor. All of them are marked |
| `]e`, `[e`, `]d`, `[d` | Next, previous error; with `d` also warnings |
| `jk` or `jj` | Leave insert mode |
| `Tab`, `Shift+Tab` on a selection | Indent, unindent it. It stays selected |
| `q` in help, error lists and `:checkhealth` | Close the window |
| `<Leader>u` and `w`, `s`, `n`, `g`, `r`, `h`, `d`, `a`, `m` | Switch on or off: line wrap, spell check, relative line numbers, indent lines, marked words, type hints, error messages, auto-close brackets, rendered Markdown |
| `<Leader>m` in a Markdown file | Open it in the browser as a page, to fill in tables and edit it. See [Markdown in the browser](#markdown-in-the-browser) |
| `z1` to `z7`, `zR`, `zM` | Fold one level, open all folds, close all folds |

Deleting with `d`, `D` and `C` does not change what you copied. `x` and `X` cut to the system clipboard.

Many terminals, such as GNOME Terminal, send `Ctrl+Shift+I` as `Tab`, which indents a selection. Use `<Leader>lf` there.

Some things happen by themselves (`lua/user/conveniences.lua`, and one file for each plugin in `lua/plugins/`):

- Brackets, quotes and HTML tags are closed while you type.
- Each indent level has a line in its own color, brighter for the block with the cursor.
- While a list, a box with places or a diff is open, the line at the bottom shows the full path of the selected or
  compared file.
- A file opens at the line where you left it, and saving creates missing folders.
- Closed folds are closed again after a restart in the same folder, also when lines were added or removed in the meantime.
- Markdown files over 0.5 MB have simpler colors and no folds, and are not rendered, because they made Neovim freeze.
- The colors of a search go away when you do something else.

**To change a key or its description, edit only `lua/user/keybinds.lua`.** What is in there wins over the keys of the
plugins and of Neovim.

After a change, save the file and run `:Reload`. It starts Neovim again by itself, so that every change counts, and
brings your files back. The file tree and terminals are closed. The Claude in tmux keeps running. For one inside Neovim
it asks first: that one ends, and `Ctrl+G` then continues its last conversation.

## Markdown in the browser

`<Leader>m` opens the Markdown file as a page that you can edit. It works offline, on Linux, WSL and Windows, and
needs no other program: Neovim is the web server, and the libraries are in `markdown/libraries/`.

| On the page | What it does |
|---|---|
| Click a table cell | Fill it in. `Tab` and `Shift+Tab` go to the next and previous cell, `Enter` to the one below, `Shift+Enter` starts a new line, `Esc` cancels |
| `+` and `×` beside a table row | Add a row below, delete the row |
| Click a check box | Tick it |
| Click other text or code | Edit its Markdown. A click elsewhere or `Ctrl+Enter` keeps it, `Esc` cancels. Click below the text to add some |
| `Ctrl+S`, `Ctrl+Z`, `Ctrl+Y` | Save the file, undo, redo |
| `Ctrl`+click a link | Open it, also another Markdown file of the project |
| The files on the left | Open another file. `●` has unsaved changes, `☰` hides the list |
| The menu at the top, `☾` or `☀` | Choose a theme (Brogrammer, Tokyo Night, Catppuccin, Word) and its dark or light colors. It remembers both. Prints are always light |
| `Ctrl+P` | Print it, or save a PDF |

- Changes appear at once on both sides, also when they are not saved: what you type in Neovim is on the page, and what
  you fill in on the page can be undone with `u` in Neovim.
- At the first change of a file, the page asks whether to change this file or a new copy with the date in its name.
- The page only works while that Neovim is open, and only on this computer.
- Each theme is a file in `markdown/themes/`. Dark Brogrammer has the colors of `lua/user/brogrammer_colors.lua`. For another
  one, also add its name in `page.html` and `theme.js`. The look of the text is in `markdown/text.css`. To test a change: `node markdown/test/edits_test.js` and
  `nvim --clean --headless -l markdown/test/server_test.lua`.

## Working on several projects

Start Neovim in the project, in its own tmux window (`Ctrl+B c`, then `cd` and `nvim`). It opens with the splits that
the project had last time. Only keep the projects open that you work on, because each Neovim runs its own language
servers.

A possible layout is one tmux session with your services and one with a window for each project. The main Claude
gets a session of its own, `claude-main`, the first time you press `Ctrl+G`. It starts in the folder that holds the
projects, or in the project itself when there are no others beside it, and goes on when you close Neovim.

| Key | In tmux |
|---|---|
| `Ctrl+B c`, `Ctrl+B n` / `p`, `Ctrl+B 1` | New window, next / previous one, window 1 |
| `Ctrl+B %`, `Ctrl+B "`, `Ctrl+B` arrow | Split to the right, split below, go to another pane |
| `Ctrl+B z` | Make this pane large, and small again |
| `Ctrl+B s`, `Ctrl+B d` | Choose a session, leave tmux running and go out |
| `Ctrl+B [`, then `v` and `y` | Scroll, select and copy |
| `Ctrl+B Ctrl+B` | Sends `Ctrl+B` to Neovim (run the Python file) |

| Key | Claude in Neovim |
|---|---|
| `Ctrl+G` | Show or hide the main Claude. Without tmux: the Claude of this Neovim |
| Mouse wheel or click on the bar at the bottom of the popup | Change the tmux tab behind the popup. The bar of the terminal itself is hidden meanwhile, because tmux ignores the mouse outside a popup |
| `<Leader>aG` | A Claude for only this project |
| `<Leader>as` | Add the change under the cursor, the line or the selection to its prompt. You write the question and send it |
| `<Leader>al` | List the files that Claude changed in this project, to accept (`a`) or deny (`d` or `r`) them. `Enter` opens the full diff, where you answer single changes. `?` shows the keys in both. With several sessions you choose one, or all merged |
| `<Leader>ah` | Your answers so far. `u` takes one back |
| `<Leader>ag` | Also review Git changes that Claude did not make |
| `<Leader>ap`, `<Leader>aP` | What changed in Claude's plan since your last answer, or choose another plan. The keys are those of the diff: `n` and `b` go to the next and previous change and on to the next answer, `N` and `B` to the next and previous answer, `L` lists the answers, `?` shows all keys. It is shown as rendered Markdown, only a changed table row stays plain text; `m` switches to plain text and back, also in the review |

The main Claude does not see your selection by itself. Its edits are reviewed afterwards with `<Leader>al`.

### Git changes in the review

The title of the list, and the label at the top right of a diff, show whether they are included. With `GIT: INCLUDED`, the review lists all
unstaged and new files of the repository, and the answers have another meaning:

| | `GIT: OFF` | `GIT: INCLUDED` |
|---|---|---|
| Accept (`a`, all: `A`) | Keeps the change | Leaves it unstaged, and does not list it again until you close Neovim |
| Stage and accept (`s`, all: `S`) | | Stages the change |
| Deny or reject (`d` or `r`, all: `D` or `R`) | Puts the original text back in the file | Leaves it unstaged. The file does not change |
| Undo (`u`) | Takes back the last answer | Takes back the last answer, also in what is staged |

What you denied is listed again when you open the review the next time. What you accepted is listed again when those
lines change, or when the staged version of the file changes outside the review, for example by a commit. `<Leader>aa` and
`<Leader>aA` accept without staging. In the list, `s` stages the whole file. Nothing is committed.

### From VS Code

| VS Code | Here |
|---|---|
| `Ctrl+P` | `<Leader>ff` |
| `Ctrl+Shift+F` | `<Leader>fw` |
| `Ctrl+Shift+P` | `Space` and waiting shows the keys |
| `Ctrl+B` (side bar) | `<Leader>e`, and `<Leader>o` to go there and back |
| `F12`, `Shift+F12` | `gd`, `<Leader>lR` |
| `F2`, `Ctrl+.` | `<Leader>lr`, `<Leader>la` |
| `Ctrl+/` | `gcc` for the line, `gc` for a selection |
| `Ctrl+Tab`, `Ctrl+W` | `Alt+.` and `Alt+,`, `<Leader>c` |
| `Ctrl+\` | `Ctrl+W v` to the right, `Ctrl+W s` below, then `Ctrl+h/j/k/l` to move |
| `` Ctrl+` `` | `<Leader>tt` |
| Source Control | `<Leader>gg`, or `<Leader>ag` and `<Leader>al` |

## Install this config

### Linux

```sh
git clone --single-branch -b from-scratch https://github.com/padmassun/nvim.git "${XDG_CONFIG_HOME:-$HOME/.config}"/nvim
```

### Windows

CMD:

```bat
git clone --single-branch -b from-scratch https://github.com/padmassun/nvim.git "%localappdata%\nvim"
```

PowerShell:

```powershell
git clone --single-branch -b from-scratch https://github.com/padmassun/nvim.git "${env:LOCALAPPDATA}\nvim"
```

### First start

1. Run `nvim` and wait until all plugins are installed. The language servers, formatters and code colors follow, with
   a message for each tool.
2. Run `:Mason` to see whether they are all installed, then restart Neovim.
3. To use Claude Code, run the setup script from the "Claude Code" section above.
4. Run `:checkhealth` if something does not work. Warnings about the Perl and Ruby providers can be ignored.

### Updating

Run `git pull` in the config folder, then `:Lazy sync` in Neovim, and restart it. `:Mason` updates the language servers
and formatters: press `U` there.

### Only Vim

For machines without Neovim, plugins or internet, such as servers, `vim/` has the same keys and settings for plain Vim.
Neovim does not read these files.

| File | For |
|---|---|
| `vim/vimrc` | Vim 8 or newer |
| `vim/vimrc.tiny` | `vim.tiny`, which is often what `vi` starts |
| `vim/vimrc.combined` | Both in one file, when you don't know which Vim a machine has |

Copy one of them to the machine as `~/.vimrc`, with `scp`, a USB stick or by pasting it. Keep the old file first, if
there is one:

```sh
ssh server 'test ! -e ~/.vimrc || mv ~/.vimrc ~/.vimrc.before'
scp vim/vimrc.combined server:.vimrc
```

`vimrc.combined` is made from the other two. After a change in one of them, run `vim/combine.sh`.

What differs from Neovim:

| Key | In Vim | In `vim.tiny` |
|---|---|---|
| `<Leader>/` | Clears the search highlight, instead of `Esc` | The same |
| `<Leader>e` | Vim's own file explorer | - |
| `<Leader>ff` | Type a part of the name, then `Tab` | The same |
| `<Leader>fb`, `<Leader>hh` | Lists the open files: type a number or a name | The same |
| `<Leader>fw` | Searches text, with the results in a list below | - |
| `<Leader>c`, `<Leader>q`, `<Leader>Q` | Ask about unsaved changes | Refuse when there are unsaved changes |
| `d`, `D`, `C` | The same | Also ignore a register that you name |
| `<Leader>lf` | Only corrects the indentation | - |
| `<Leader>tt`, `<Leader>tc` | Terminal (before Vim 8.1: a shell until you type `exit`), Python command | - |

`vim.tiny` has no code colors, no folds and no marked brackets. It jumps shortly to the partner of a bracket that you
type. Many servers have a Vim without the system clipboard; there, copying works inside Vim only.

### Changing from the AstroNvim version

The `astrovim` branch has the earlier version, on AstroNvim. To change a computer that uses it, run this in the config
folder and start Neovim again:

```sh
git remote set-branches --add origin from-scratch
git fetch origin
git switch from-scratch
```

Both versions keep their own plugins and sessions, so `git switch astrovim` goes back. They share the tools of Mason.
