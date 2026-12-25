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

Folders outside the project folder are also compared when they are listed in ~/.claude/review-folders, one
folder per line ("~" works, and "#" starts a comment). Each has its own snapshot. Changes that something else
makes in them while a command runs are recorded too.

In a listed folder, only files that matter for a review are compared: in a Git repository, not the ignored ones,
and everywhere no build output, caches, backups or binary files.

Not covered: files outside the project folder and the listed folders, SKIPPED_FOLDERS, Python environments, log files,
files over LARGEST_FILE_BYTES, and changes that a background command makes after it was started.

It never blocks a command: on any problem it prints the reason to stderr and lets Claude continue.
"""
import contextlib
import hashlib
import json
import os
import sqlite3
import stat
import subprocess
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


# Also skipped in listed folders
CLUTTER_FOLDERS = {".cache", ".idea", ".vscode", "build", "coverage", "dist", "target"}
CLUTTER_ENDINGS = (
    "~", ".bak", ".tmp", ".orig", ".rej", ".o", ".a", ".so", ".dll", ".dylib", ".exe", ".class", ".jar",
    ".zip", ".gz", ".xz", ".7z", ".tar", ".png", ".jpg", ".jpeg", ".gif", ".webp", ".ico", ".pdf",
    ".mp3", ".mp4", ".webm", ".ttf", ".otf", ".woff", ".woff2", ".sqlite", ".db", ".spl",
)  # fmt: skip


class FolderTooLarge(Exception):
    pass


def is_junction(entry):
    """A Windows folder that points to another one, possibly to a folder above it."""
    if os.name != "nt":
        return False
    return entry.stat(follow_symlinks=False).st_reparse_tag == stat.IO_REPARSE_TAG_MOUNT_POINT


def git_files(folder, which=("--cached", "--others")):
    """The files that Git does not ignore, or None when the folder is not in a Git repository."""
    command = ["git", "-C", folder, "ls-files", "-z", *which, "--exclude-standard"]
    try:
        result = subprocess.run(command, capture_output=True, check=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    names = [os.fsdecode(name) for name in result.stdout.split(b"\0") if name]
    # A name that ends in "/" is a folder
    return [os.path.join(folder, os.path.normpath(name)) + (os.sep if name.endswith("/") else "") for name in names]


def ignored_paths(folder):
    """The ignored files, and the ignored folders with a separator at the end."""
    return git_files(folder, ("--others", "--ignored", "--directory")) or []


def scan_listed(folder):
    """Like scan, for a listed folder: without the files that do not matter for a review."""
    paths = git_files(folder)
    if paths is None:  # not a Git repository
        paths = [os.fsdecode(path) for path in scan(folder)]
    files = {}
    total_bytes = 0
    for path in paths:
        parts = os.path.relpath(path, folder).split(os.sep)
        if (SKIPPED_FOLDERS | CLUTTER_FOLDERS).intersection(parts[:-1]):
            continue
        if path.endswith(SKIPPED_ENDINGS + CLUTTER_ENDINGS):
            continue
        try:
            status = os.lstat(path)
        except OSError:
            continue  # deleted, but still known to Git
        if not stat.S_ISREG(status.st_mode):
            continue
        files[os.fsencode(path)] = (status.st_size, status.st_mtime_ns, status.st_ctime_ns)
        if status.st_size <= LARGEST_FILE_BYTES:
            total_bytes += status.st_size
        if len(files) > MOST_FILES or total_bytes > MOST_BYTES:
            raise FolderTooLarge
    return files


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
    database.execute("CREATE TABLE IF NOT EXISTS ignored (path BLOB PRIMARY KEY)")
    return database


def differences(database, project_folder, is_listed):
    """Returns the current files, and the paths that are not the same as in the snapshot."""
    current = scan_listed(project_folder) if is_listed else scan(project_folder)
    known = {row[0]: row[1:] for row in database.execute("SELECT path, size, modified, changed FROM files")}
    changed = [path for path, status in current.items() if known.get(path) != status]
    deleted = [path for path in known if path not in current]
    return current, known, changed, deleted


def save_file(database, path, status, content):
    database.execute("INSERT OR REPLACE INTO files VALUES (?, ?, ?, ?, ?)", (path, *status, content))


def before_command(database, call, project_folder, is_listed):
    now = time.time()
    database.execute("DELETE FROM commands WHERE started < ?", (now - COMMAND_EXPIRES_SECONDS,))
    # While another command runs, its changes must stay visible as differences from the snapshot
    if not database.execute("SELECT 1 FROM commands").fetchone():
        current, _, changed, deleted = differences(database, project_folder, is_listed)
        for path in changed:
            save_file(database, path, current[path], read_content(path, current[path][0]))
        database.executemany("DELETE FROM files WHERE path = ?", [(path,) for path in deleted])
        if is_listed:
            database.execute("DELETE FROM ignored")
            rows = [(os.fsencode(path),) for path in ignored_paths(project_folder)]
            database.executemany("INSERT OR IGNORE INTO ignored VALUES (?)", rows)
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


def after_command(database, call, project_folder, is_listed):
    command = (call.get("tool_use_id"),)
    started = database.execute("SELECT started FROM commands WHERE id = ?", command).fetchone()
    if not started:
        return  # there is no snapshot from before this command
    database.execute("DELETE FROM commands WHERE id = ?", command)

    current, known, changed, deleted = differences(database, project_folder, is_listed)
    reviewed = reviewed_contents(started[0]) if changed or deleted else set()
    not_saved = []
    ignored = {row[0] for row in database.execute("SELECT path FROM ignored")} if is_listed else set()
    ignored_folders = tuple(path for path in ignored if path.endswith(os.fsencode(os.sep)))
    for path in changed + deleted:
        original = None
        if path in known:
            original = database.execute("SELECT content FROM files WHERE path = ?", (path,)).fetchone()[0]
        if path not in current:
            content = None
            database.execute("DELETE FROM files WHERE path = ?", (path,))
            if os.path.lexists(path):
                continue  # still there, only ignored now
        else:
            content = read_content(path, current[path][0])
            save_file(database, path, current[path], content)
        # A file that is no longer ignored was not created by the command. Rejecting it would delete it.
        if path not in known and (path in ignored or path.startswith(ignored_folders)):
            continue
        if is_listed and path not in known and max(current[path][1:]) / 1e9 < started[0] - 2:
            continue
        if b"\0" in (content or b"") or (content is None and b"\0" in (original or b"")):
            continue  # a binary file cannot be reviewed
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


def listed_folders():
    """The folders of ~/.claude/review-folders that exist."""
    claude_folder = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    try:
        with open(os.path.join(claude_folder, "review-folders"), encoding="utf-8") as file:
            lines = [line.strip() for line in file]
    except OSError:
        return []
    folders = [os.path.realpath(os.path.expanduser(line)) for line in lines if line and not line.startswith("#")]
    return [folder for folder in folders if os.path.isdir(folder)]


def folders_to_compare(project_folder):
    """The project folder, and the listed folders that are not already part of it."""
    folders = [project_folder]
    for folder in listed_folders():
        inside = os.path.relpath(folder, project_folder).split(os.sep)
        is_covered = inside[0] != os.pardir and not SKIPPED_FOLDERS.intersection(inside)
        if not is_covered and folder not in folders:
            folders.append(folder)
    return folders


def handle(call, folder, is_listed):
    event = call.get("hook_event_name")
    path = snapshot_path(folder)
    if event != "PreToolUse" and not os.path.exists(path):
        return
    try:
        with contextlib.closing(open_snapshot(path)) as database:
            try:
                if event == "PreToolUse":
                    before_command(database, call, folder, is_listed)
                elif event == "UserPromptSubmit":
                    database.execute("DELETE FROM commands WHERE session = ?", (call.get("session_id"),))
                else:
                    after_command(database, call, folder, is_listed)
            except FolderTooLarge:
                session = (call.get("session_id"),)
                if not database.execute("SELECT 1 FROM warned WHERE session = ?", session).fetchone():
                    database.execute("INSERT INTO warned VALUES (?)", session)
                    show_message(f"{folder} is too large to list changes by shell commands in the review list.")
            database.execute("COMMIT")
    except sqlite3.OperationalError:
        raise  # for example locked by another session: the snapshot itself is fine
    except sqlite3.DatabaseError:
        os.remove(path)  # broken: the next command makes a new one
        raise


def main():
    call = record_original.read_call()
    listed = listed_folders()
    for folder in folders_to_compare(record_original.project_folder_of(call)):
        try:
            handle(call, folder, folder in listed)
        except Exception as error:  # one folder must not stop the others
            print(f"record_shell_changes.py: {folder}: {error}", file=sys.stderr)


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # a command must never fail because of this hook
        print(f"record_shell_changes.py: {error}", file=sys.stderr)
