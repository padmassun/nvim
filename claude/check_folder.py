#!/usr/bin/env python3
"""Claude Code SessionStart hook: says when Claude is started in a folder that is not on the list of
recorded folders, ~/.claude/review-folders (see record_shell_changes.py).

    check_folder.py          the hook: reads the call of Claude Code, and prints the warning
    check_folder.py --add    adds the current folder to the list

It never stops Claude: on any problem it prints the reason to stderr.
"""
import json
import os
import sys

sys.dont_write_bytecode = True  # keeps __pycache__ out of the Neovim config
import record_original  # noqa: E402
import record_shell_changes  # noqa: E402

CLAUDE_FOLDER = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
LIST_FILE = os.path.join(CLAUDE_FOLDER, "review-folders")


def is_listed(folder):
    for listed in record_shell_changes.listed_folders():
        if os.path.relpath(folder, listed).split(os.sep)[0] != os.pardir:
            return True
    return False


def is_too_large(folder):
    """The home folder and the folders above it."""
    home = os.path.realpath(os.path.expanduser("~"))
    return os.path.relpath(home, folder).split(os.sep)[0] != os.pardir


def add(folder):
    if is_too_large(folder):
        sys.exit(f"{folder} is too large to record")
    if is_listed(folder):
        print(f"Already on the list: {folder}")
        return
    os.makedirs(CLAUDE_FOLDER, exist_ok=True)
    with open(LIST_FILE, "a+b") as file:
        # Start on a new line, also when the last one has no end
        if file.tell() > 0:
            file.seek(-1, os.SEEK_END)
            if file.read(1) != b"\n":
                file.write(b"\n")
        file.write(os.fsencode(folder) + b"\n")
    print(f"Added to {LIST_FILE}: {folder}")


def warning_for(folder):
    """The text of the warning, or None when there is nothing to say."""
    if is_too_large(folder) or is_listed(folder):
        return None
    python = "python" if os.name == "nt" else "python3"
    return (
        f"{folder} is not a recorded folder. Shell command changes made here by Claude sessions started "
        f'elsewhere are not listed for review. To record it: ! {python} "{os.path.abspath(__file__)}" --add'
    )


def main():
    if sys.argv[1:] == ["--add"]:
        add(os.path.realpath(os.getcwd()))
        return
    message = warning_for(record_original.project_folder_of(record_original.read_call()))
    if message:
        print(json.dumps({"systemMessage": message}))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # a session must never fail because of this hook
        print(f"check_folder.py: {error}", file=sys.stderr)
