#!/usr/bin/env python3
"""Claude Code hook: finds the files that Claude changes through shell commands.

record_original.py saves the original of a file before Claude edits it with its edit tools. A shell
command does not say which files it will change, so this hook compares the project folder before
and after each command, and adds the differences to the same records for the review list.

It runs for these events:
    PreToolUse (Bash, PowerShell)            brings the snapshot of the project folder up to date
    PostToolUse (Bash, PowerShell)           records what differs from the snapshot
    PostToolUseFailure (Bash, PowerShell)    the same, because a failed command can have changed files too
    UserPromptSubmit                         forgets commands that never ran, for example denied ones

The snapshot is one SQLite file for each project folder, in ~/.cache/claude-snapshots. The first
command copies all files, and later ones only the files with another size or time.

Not covered: files outside the project folder, SKIPPED_FOLDERS, Python environments, log files,
files over LARGEST_FILE_BYTES, and changes that a background command makes after it was started.

It never blocks a command: on any problem it prints the reason to stderr and lets Claude continue.
"""
import contextlib
import hashlib
import json
import os
import sqlite3
import stat
import sys
import time

sys.dont_write_bytecode = True  # keeps __pycache__ out of the Neovim config
import record_original  # noqa: E402

SNAPSHOT_FOLDER = os.path.join(os.path.dirname(record_original.CACHE_FOLDER), "claude-snapshots")
LARGEST_FILE_BYTES = 2 * 1024 * 1024
MOST_FILES = 50_000
MOST_BYTES = 1024**3
COMMAND_EXPIRES_SECONDS = 600  # the longest time that Claude lets a command run
SKIPPED_FOLDERS = {
    ".git", ".hg", ".svn", "node_modules", "__pycache__", ".venv", ".tox",
    ".mypy_cache", ".pytest_cache", ".ruff_cache",
}  # fmt: skip
# More folder names to skip, separated by ":". Set it under "env" in ~/.claude/settings.json, for example for
# folders where running services write their data.
SKIPPED_FOLDERS.update(filter(None, os.environ.get("CLAUDE_REVIEW_SKIP_FOLDERS", "").split(":")))
SKIPPED_ENDINGS = (".log", ".pyc", ".swp", ".swo")


class FolderTooLarge(Exception):
    pass


def is_junction(entry):
    """A Windows folder that points to another one, possibly to a folder above it."""
    if os.name != "nt":
        return False
    return entry.stat(follow_symlinks=False).st_reparse_tag == stat.IO_REPARSE_TAG_MOUNT_POINT


def scan(project_folder):
    """Returns {path: (size, modified time, changed time)} of all files to watch."""
    files = {}
    total_bytes = 0
    folders = [project_folder]
    while folders:
        try:
            entries = list(os.scandir(folders.pop()))
        except OSError:
            continue  # not readable, or deleted in the meantime
        if any(entry.name == "pyvenv.cfg" for entry in entries):
            continue  # a Python environment
        for entry in entries:
            try:
                if entry.is_dir(follow_symlinks=False):
                    if entry.name not in SKIPPED_FOLDERS and not is_junction(entry):
                        folders.append(entry.path)
                    continue
                if not entry.is_file(follow_symlinks=False) or entry.name.endswith(SKIPPED_ENDINGS):
                    continue
                status = entry.stat(follow_symlinks=False)
            except OSError:
                continue
            files[os.fsencode(entry.path)] = (status.st_size, status.st_mtime_ns, status.st_ctime_ns)
            if status.st_size <= LARGEST_FILE_BYTES:
                total_bytes += status.st_size
            if len(files) > MOST_FILES or total_bytes > MOST_BYTES:
                raise FolderTooLarge
    return files


def read_content(path, size):
    """Returns the content, or None for a file that is too large or not readable."""
    if size > LARGEST_FILE_BYTES:
        return None
    try:
        with open(path, "rb") as file:
            return file.read()
    except OSError:
        return None


def delete_old_snapshots():
    oldest_allowed = time.time() - record_original.KEEP_DAYS * 24 * 3600
    for entry in os.scandir(SNAPSHOT_FOLDER):
        if entry.stat().st_mtime < oldest_allowed:
            os.remove(entry.path)


def snapshot_path(project_folder):
    return os.path.join(SNAPSHOT_FOLDER, hashlib.sha1(os.fsencode(project_folder)).hexdigest() + ".sqlite")


def open_snapshot(path):
    os.umask(0o077)
    if not os.path.exists(path):
        os.makedirs(SNAPSHOT_FOLDER, exist_ok=True)
        delete_old_snapshots()
    # Autocommit, so that "BEGIN IMMEDIATE" below also locks out a hook of another session
    database = sqlite3.connect(path, timeout=30, isolation_level=None)
    database.execute("PRAGMA synchronous = OFF")  # a broken snapshot is only made again
    database.execute("BEGIN IMMEDIATE")
    database.execute(
        "CREATE TABLE IF NOT EXISTS files (path BLOB PRIMARY KEY, size INT, modified INT, changed INT, content BLOB)"
    )
    database.execute("CREATE TABLE IF NOT EXISTS commands (id TEXT PRIMARY KEY, session TEXT, started REAL)")
    database.execute("CREATE TABLE IF NOT EXISTS warned (session TEXT PRIMARY KEY)")
    return database


def differences(database, project_folder):
    """Returns the current files, and the paths that are not the same as in the snapshot."""
    current = scan(project_folder)
    known = {row[0]: row[1:] for row in database.execute("SELECT path, size, modified, changed FROM files")}
    changed = [path for path, status in current.items() if known.get(path) != status]
    deleted = [path for path in known if path not in current]
    return current, known, changed, deleted


def save_file(database, path, status, content):
    database.execute("INSERT OR REPLACE INTO files VALUES (?, ?, ?, ?, ?)", (path, *status, content))


def before_command(database, call, project_folder):
    now = time.time()
    database.execute("DELETE FROM commands WHERE started < ?", (now - COMMAND_EXPIRES_SECONDS,))
    # While another command runs, its changes must stay visible as differences from the snapshot
    if not database.execute("SELECT 1 FROM commands").fetchone():
        current, _, changed, deleted = differences(database, project_folder)
        for path in changed:
            save_file(database, path, current[path], read_content(path, current[path][0]))
        database.executemany("DELETE FROM files WHERE path = ?", [(path,) for path in deleted])
    database.execute(
        "INSERT OR REPLACE INTO commands VALUES (?, ?, ?)", (call.get("tool_use_id"), call.get("session_id"), now)
    )


def add_record(call, path, original):
    """original: the content before the command, or None for a file that did not exist"""
    record = record_original.record_path(record_original.open_session(call), path)
    if os.path.exists(record + ".json"):
        return  # already recorded: only the content before the first change counts
    if original is not None:
        with open(record + ".orig", "wb") as file:
            file.write(original)
    record_original.write_json(record + ".json", {"path": os.fsdecode(path), "existed": original is not None})


def reviewed_contents(started):
    """Returns {(path, hash of the content)} that the user's own answers wrote since that time.

    A file that is rejected in Neovim or with claude_review.py while a command runs also differs from
    the snapshot, but that is not a change by Claude. The hash is None for a deleted file.
    """
    contents = set()
    if not os.path.isdir(record_original.CACHE_FOLDER):
        return contents  # nothing was recorded yet, so nothing was answered
    for session in os.scandir(record_original.CACHE_FOLDER):
        try:
            entries = [entry for entry in os.scandir(os.path.join(session.path, "history")) if entry.is_file()]
        except OSError:
            continue  # nothing was answered in this session
        for entry in entries:
            if not entry.name.endswith(".json") or entry.stat().st_mtime < started - 1:
                continue
            try:
                with open(entry.path, encoding="utf-8", errors="surrogateescape") as file:
                    answer = json.load(file)
                written = answer.get("undone_current") if answer.get("undone") else (answer["after"] or {}).get("current")
                contents.add((os.fsencode(answer["path"]), written))
            except (OSError, ValueError, KeyError):
                continue
    return contents


def after_command(database, call, project_folder):
    command = (call.get("tool_use_id"),)
    started = database.execute("SELECT started FROM commands WHERE id = ?", command).fetchone()
    if not started:
        return  # there is no snapshot from before this command
    database.execute("DELETE FROM commands WHERE id = ?", command)

    current, known, changed, deleted = differences(database, project_folder)
    reviewed = reviewed_contents(started[0]) if changed or deleted else set()
    not_saved = []
    for path in changed + deleted:
        original = None
        if path in known:
            original = database.execute("SELECT content FROM files WHERE path = ?", (path,)).fetchone()[0]
        if path not in current:
            content = None
            database.execute("DELETE FROM files WHERE path = ?", (path,))
        else:
            content = read_content(path, current[path][0])
            save_file(database, path, current[path], content)
        content_hash = None if content is None else hashlib.sha256(content).hexdigest()
        if (path, content_hash) in reviewed:
            continue
        if path in known and original is None:
            not_saved.append(os.path.relpath(os.fsdecode(path), project_folder))
        elif path not in known or content != original:
            add_record(call, path, original)
    if not_saved:
        show_message(f"Too large for the review list, but changed by a shell command: {', '.join(not_saved[:5])}")


def show_message(text):
    print(json.dumps({"systemMessage": text}))


def main():
    call = record_original.read_call()
    event = call.get("hook_event_name")
    project_folder = record_original.project_folder_of(call)
    path = snapshot_path(project_folder)
    if event != "PreToolUse" and not os.path.exists(path):
        return
    try:
        with contextlib.closing(open_snapshot(path)) as database:
            try:
                if event == "PreToolUse":
                    before_command(database, call, project_folder)
                elif event == "UserPromptSubmit":
                    database.execute("DELETE FROM commands WHERE session = ?", (call.get("session_id"),))
                else:
                    after_command(database, call, project_folder)
            except FolderTooLarge:
                session = (call.get("session_id"),)
                if not database.execute("SELECT 1 FROM warned WHERE session = ?", session).fetchone():
                    database.execute("INSERT INTO warned VALUES (?)", session)
                    show_message("This folder is too large to list changes by shell commands in the review list.")
            database.execute("COMMIT")
    except sqlite3.OperationalError:
        raise  # for example locked by another session: the snapshot itself is fine
    except sqlite3.DatabaseError:
        os.remove(path)  # broken: the next command makes a new one
        raise


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # a command must never fail because of this hook
        print(f"record_shell_changes.py: {error}", file=sys.stderr)
