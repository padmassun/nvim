# NeoVim for Python Web Development & Software Development Setup Guide

## Tools to install first

These commands are for Ubuntu / WSL (x86_64). Install the tools before the first start of Neovim.

| Tool | Needed for | Required |
|---|---|---|
| Neovim 0.13 | The editor | Yes |
| git, curl, unzip, tar | Downloading plugins and Mason packages | Yes |
| gcc, make | Building treesitter parsers | Yes |
| ripgrep (`rg`) | Searching in files (`<Leader>fw`) | Yes |
| Python 3 with venv and pip | Mason's Python tools (black, isort, debugpy) | Yes |
| Node.js 24 | HTML, CSS, JSON and TypeScript language servers, prettier | Yes |
| djhtml | Correcting the indentation of Django templates on save | Optional |
| Nerd Font | Icons | Yes |
| xsel | Sharing the clipboard with the system | Yes |
| lazygit | Git window (`<Leader>gg`) | Optional |
| Claude Code | AI assistant (`<C-g>`, `<Leader>a`) | Optional |

The language servers and formatters themselves are installed by Mason inside Neovim.

### Ubuntu packages

```sh
sudo apt update
sudo apt install git curl unzip tar xz-utils gcc make ripgrep xsel python3 python3-venv python3-pip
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

### Claude Code

```sh
curl -fsSL https://claude.ai/install.sh | bash
```

Run `claude` once in a terminal to sign in.

To review the files that Claude changed in a session (`<Leader>al`), also in folders without git, add these
hooks to `~/.claude/settings.json`. Keep the hooks that are already there.

- `record_original.py` keeps a copy of each file before Claude first edits it, in `~/.cache/claude-changes`.
- `record_shell_changes.py` finds files that Claude changes through shell commands. It keeps a copy of the
  project folder in `~/.cache/claude-snapshots`, without files over 2 MB, logs, `.git`, `node_modules` and
  Python environments. It does nothing in folders with more than 50,000 files or 1 GB.

Both delete copies that were not used for 14 days.

`claude_review.py` does the same review in a terminal, without Neovim, and works on the same changes and
history. Link it to a folder in the `PATH`, then run `claude-review` in the project folder
(`claude-review --help` lists the commands):

```sh
ln -s ~/.config/nvim/claude/claude_review.py ~/.local/bin/claude-review
```

To leave out more folders, for example where running services write their data, add their names to `env` in the
same file: `"env": { "CLAUDE_REVIEW_SKIP_FOLDERS": "data:logs" }`.

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Edit|Write|NotebookEdit",
        "hooks": [
          { "type": "command", "command": "python3 ~/.config/nvim/claude/record_original.py", "timeout": 10 }
        ]
      },
      {
        "matcher": "Bash",
        "hooks": [
          { "type": "command", "command": "python3 ~/.config/nvim/claude/record_shell_changes.py", "timeout": 60 }
        ]
      }
    ],
    "PostToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          { "type": "command", "command": "python3 ~/.config/nvim/claude/record_shell_changes.py", "timeout": 60 }
        ]
      }
    ],
    "PostToolUseFailure": [
      {
        "matcher": "Bash",
        "hooks": [
          { "type": "command", "command": "python3 ~/.config/nvim/claude/record_shell_changes.py", "timeout": 60 }
        ]
      }
    ],
    "UserPromptSubmit": [
      {
        "hooks": [
          { "type": "command", "command": "python3 ~/.config/nvim/claude/record_shell_changes.py", "timeout": 60 }
        ]
      }
    ]
  }
}
```

### Nerd Font

Download a font from https://www.nerdfonts.com/font-downloads (for example UbuntuMono or CaskaydiaCove),
install it, and select it in the terminal. On WSL, install it in Windows and select it in Windows Terminal
under Settings > Profiles > Defaults > Appearance.

## Install this config

### Linux

```sh
git clone --single-branch -b astrovim https://github.com/padmassun/nvim.git "${XDG_CONFIG_HOME:-$HOME/.config}"/nvim
```

### Windows

CMD:

```sh
git clone --single-branch -b astrovim https://github.com/padmassun/nvim.git "%localappdata%\nvim"
```

Powershell:

```sh
git clone --single-branch -b astrovim https://github.com/padmassun/nvim.git "${env:LOCALAPPDATA}\nvim"
```

### First start

1. Run `nvim` and wait until all plugins are installed, then quit and start it again.
2. Run `:Mason` to see whether the language servers and formatters are installed.
3. Run `:checkhealth` if something does not work. Warnings about the Perl and Ruby providers can be ignored.
