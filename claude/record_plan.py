#!/usr/bin/env python3
"""Claude Code hook: keeps a version of the plan for each answer of the user.

Before Claude asks a question, before it presents a plan and when it stops, every plan that changed is saved as a new
version. Neovim shows what changed between two versions (lua/user/plan_changes.lua, <Leader>ap).

A plan is a Markdown file in a folder "plans": in ~/.claude, in the folder of this session, or in a folder of
~/.claude/review-folders. It may also be one folder deeper (plans/subject/name.md), except in "archive". Outside ~/.claude it needs the heading "## Change log", so that other documents there are left
alone. The last row of the table under that heading becomes the name of the version.

Copy: a plan in ~/.claude/plans with the line
    **Copy:** `~/some/project/plans/name.md`
is also written to that file, because Claude may only write its own plan file while it plans. The copy has to be in a
folder "plans" or one folder below it. It is never written over changes that somebody else made in it.

Layout: ~/.cache/claude-plans/<hash of the path>/plan.json, and 0001.md, 0001.json, 0002.md ... for the versions.
It never blocks Claude: on any problem it prints the reason to stderr.

    record_plan.py --add PLAN VERSION_FILE NAME [TIME]    adds an old version by hand, the oldest first
"""
import glob
import hashlib
import json
import os
import re
import sys
import time

sys.dont_write_bytecode = True  # keeps __pycache__ out of the Neovim config
import record_original  # noqa: E402
import record_shell_changes  # noqa: E402

PLANS_FOLDER = os.path.join(os.path.dirname(record_original.CACHE_FOLDER), "claude-plans")
CLAUDE_PLANS = os.path.join(os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude"), "plans")
CHANGE_LOG = re.compile(r"^## Change log[ \t]*$", re.MULTILINE)
COPY_LINE = re.compile(r"^\*\*Copy:\*\*[ \t]+`([^`]+\.md)`", re.MULTILINE)
RECENT_SECONDS = 24 * 3600


def read_text(path):
    try:
        with open(path, encoding="utf-8", newline="") as file:
            return file.read()
    except (OSError, UnicodeDecodeError):
        return None


def write_text(path, text):
    temporary_path = f"{path}.{os.getpid()}.tmp"
    with open(temporary_path, "w", encoding="utf-8", newline="") as file:
        file.write(text)
    os.replace(temporary_path, path)


def versions_folder(plan):
    return os.path.join(PLANS_FOLDER, hashlib.sha1(os.fsencode(plan)).hexdigest())


def version_files(folder):
    return sorted(glob.glob(os.path.join(glob.escape(folder), "[0-9]*.md")))


def name_of_version(text):
    """The last row of the change log, for example "7. Q9: the M&C gives 1, 2 or 3"."""
    heading = CHANGE_LOG.search(text)
    if not heading:
        return "without a change log"
    section = re.split(r"^#", text[heading.end() :], maxsplit=1, flags=re.MULTILINE)[0]
    rows = [line for line in section.splitlines() if line.startswith("|") and not re.match(r"^\|[\s:|-]+$", line)]
    if len(rows) < 2:
        return "first version"  # only the head of the table
    cells = [cell.strip().replace("\\|", "|") for cell in re.split(r"(?<!\\)\|", rows[-1].strip().strip("|"))]
    return ". ".join(cell for cell in cells[:2] if cell)


def add_version(plan, text, name=None, saved=None):
    """Saves the text as the newest version. Returns False when it is the same as the one before."""
    folder = versions_folder(plan)
    files = version_files(folder)
    if files and read_text(files[-1]) == text:
        return False
    os.makedirs(folder, mode=0o700, exist_ok=True)
    record_original.write_json(os.path.join(folder, "plan.json"), {"path": plan})
    number = int(os.path.basename(files[-1])[:-3]) + 1 if files else 1
    path = os.path.join(folder, f"{number:04d}")
    record_original.write_json(path + ".json", {"name": name or name_of_version(text), "saved": saved or time.time()})
    write_text(path + ".md", text)
    return True


def is_plans_folder(folder):
    """True for a folder "plans" and for a folder directly in it, except "archive"."""
    parent, name = os.path.split(folder)
    return name == "plans" or (os.path.basename(parent) == "plans" and name != "archive")


def write_copy(plan, text):
    """Writes the copy that the plan names. Returns a message when that was not possible."""
    match = COPY_LINE.search(text)
    if not match:
        return None
    target = os.path.realpath(os.path.expanduser(match.group(1)))
    if target == plan:
        return None
    if not is_plans_folder(os.path.dirname(target)) or not os.path.isdir(os.path.dirname(target)):
        return f"The plan was not copied, because this is not in an existing folder named plans: {target}"
    current = read_text(target)
    if current == text:
        return None
    if current is None and os.path.lexists(target):
        return f"The plan was not copied, because this file cannot be read: {target}"
    if current is not None and current not in (read_text(file) for file in version_files(versions_folder(plan))):
        return f"The plan was not copied to {target}: somebody else changed that file. Put both together first."
    write_text(target, text)
    return None


def plans_of(call):
    """The plans that changed in the last day."""
    folders = [os.path.realpath(CLAUDE_PLANS)]
    for folder in [record_original.project_folder_of(call), *record_shell_changes.listed_folders()]:
        plans = os.path.realpath(os.path.join(folder, "plans"))
        if plans not in folders:
            folders.append(plans)
    found = []
    for folder in folders:
        paths = glob.glob(os.path.join(glob.escape(folder), "*.md"))
        if folder != folders[0]:
            paths += glob.glob(os.path.join(glob.escape(folder), "*", "*.md"))
        for path in paths:
            if not is_plans_folder(os.path.dirname(path)):
                continue
            try:
                is_recent = os.path.getmtime(path) > time.time() - RECENT_SECONDS
            except OSError:
                continue
            text = read_text(path) if is_recent else None
            if text and (folder == folders[0] or CHANGE_LOG.search(text)):
                found.append((os.path.realpath(path), text))
    return found


def main():
    plans = plans_of(record_original.read_call())
    copies = {
        os.path.realpath(os.path.expanduser(match.group(1)))
        for path, text in plans
        if os.path.dirname(path) == os.path.realpath(CLAUDE_PLANS) and (match := COPY_LINE.search(text))
    }
    messages = []
    for path, text in plans:
        if path in copies:
            continue  # its versions are those of the plan that it is a copy of
        message = write_copy(path, text) if os.path.dirname(path) == os.path.realpath(CLAUDE_PLANS) else None
        add_version(path, text)
        if message:
            messages.append(message)
    if messages:
        print(json.dumps({"systemMessage": "\n".join(messages)}))


if __name__ == "__main__":
    try:
        if sys.argv[1:2] == ["--add"]:
            plan, version_file, name, *saved = sys.argv[2:]
            add_version(os.path.realpath(plan), read_text(version_file), name, float(saved[0]) if saved else None)
        else:
            main()
    except Exception as error:  # Claude must never stop because of this hook
        print(f"record_plan.py: {error}", file=sys.stderr)
