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

A folder of projects, which holds Git repositories but is not in one itself, is compared in parts: every
repository by the rules of a listed folder, and the other folders and files like a project folder. The size limits
count for each part, so that one large part does not stop the others.

~/.claude/review-skip-folders names folders that are never compared, for example with logs, one per line: a name
("logs") for every folder with that name, or a full path ("~/projects/app/var") for only that one. The full path can
also be that of a file, for example one with a password: no copy of it is made.

Not covered: files outside the project folder and the listed folders, SKIPPED_FOLDERS, Python environments, log files,
files over LARGEST_FILE_BYTES, and changes that a background command makes after it was started.

It never blocks a command: on any problem it prints the reason to stderr and lets Claude continue.
"""
import contextlib
import functools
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


def read_list(name):
    """The lines of a list in the folder of Claude Code. "#" starts a comment."""
    folder = os.environ.get("CLAUDE_CONFIG_DIR") or os.path.expanduser("~/.claude")
    try:
        with open(os.path.join(folder, name), encoding="utf-8") as file:
            lines = [line.strip() for line in file]
    except OSError:
        return []
    return [line for line in lines if line and not line.startswith("#")]


@functools.cache
def skip_list():
    """The names and the full paths in ~/.claude/review-skip-folders."""
    names, paths = set(), set()
    for line in read_list("review-skip-folders"):
        path = os.path.expanduser(line)
        if os.path.isabs(path):
            paths.add(os.path.normcase(os.path.realpath(path)))
        else:
            names.add(line.rstrip("/\\"))
    return names, paths


def is_skipped(folder):
    names, paths = skip_list()
    name = os.path.basename(folder)
    return name in SKIPPED_FOLDERS or name in names or os.path.normcase(folder) in paths


def run_git(folder, *arguments):
    """The output, or None when it failed."""
    try:
        result = subprocess.run(["git", "-C", folder, *arguments], capture_output=True, check=True, timeout=30)
    except (OSError, subprocess.SubprocessError):
        return None
    return result.stdout


def skip_options(folder):
    """The skip list as options for "git ls-files", so that Git does not go into those folders at all."""
    names, paths = skip_list()
    options = [f"--exclude={name}/" for name in names]
    inside = [os.path.relpath(path, os.path.normcase(folder)).replace(os.sep, "/") for path in paths]
    inside = [path for path in inside if path != "." and path.split("/")[0] != ".."]
    if inside:
        # A pattern with "/" in front starts at the top of the repository, which can be above the folder
        prefix = os.fsdecode(run_git(folder, "rev-parse", "--show-prefix") or b"").rstrip("\n")
        options += [f"--exclude=/{prefix}{path}/" for path in inside]
    return options


def git_files(folder, which=("--cached", "--others")):
    """The files that Git does not ignore, or None when the folder is not in a Git repository."""
    output = run_git(folder, "ls-files", "-z", *which, "--exclude-standard", *skip_options(folder))
    if output is None:
        return None
    names = [os.fsdecode(name) for name in output.split(b"\0") if name]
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
    # Git still lists the files in a skipped folder that were committed
    names, skipped_paths = skip_list()
    names = SKIPPED_FOLDERS | CLUTTER_FOLDERS | names
    skipped_folders = tuple(os.path.join(path, "") for path in skipped_paths)
    for path in paths:
        parts = path[len(folder) :].split(os.sep)  # os.path.relpath is slow for thousands of files
        full_path = os.path.normcase(path)
        if names.intersection(parts[:-1]) or full_path in skipped_paths or full_path.startswith(skipped_folders):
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


def scan(project_folder, only_top=False):
    """Returns {path: (size, modified time, changed time)} of all files to watch."""
    files = {}
    total_bytes = 0
    _, skipped_paths = skip_list()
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
                    if not only_top and not is_skipped(entry.path) and not is_junction(entry):
                        folders.append(entry.path)
                    continue
                if not entry.is_file(follow_symlinks=False) or entry.name.endswith(SKIPPED_ENDINGS):
                    continue
                if os.path.normcase(entry.path) in skipped_paths:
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


def is_repository(folder):
    return os.path.exists(os.path.join(folder, ".git"))


def folders_in(folder):
    """The folders directly in a folder, without the skipped ones."""
    try:
        with os.scandir(folder) as entries:
            return sorted(
                entry.path
                for entry in entries
                if entry.is_dir(follow_symlinks=False) and not is_skipped(entry.path) and not is_junction(entry)
            )
    except OSError:
        return []


def is_folder_of_projects(folder):
    home = os.path.realpath(os.path.expanduser("~"))
    if os.path.relpath(home, folder).split(os.sep)[0] != os.pardir:
        return False  # the home folder, or one above it
    above = folder
    while not is_repository(above):
        if os.path.dirname(above) == above:
            return any(is_repository(inside) for inside in folders_in(folder))
        above = os.path.dirname(above)
    return False


def scan_projects(folder):
    """Like scan, for a folder of projects. Returns the files, the repositories and the parts that are too large."""
    files, repositories, too_large = scan(folder, only_top=True), [], []
    for part in folders_in(folder):
        try:
            if is_repository(part):
                repositories.append(part)
                files.update(scan_listed(part))
            elif is_folder_of_projects(part):
                part_files, part_repositories, part_too_large = scan_projects(part)
                files.update(part_files)
                repositories += part_repositories
                too_large += part_too_large
            else:
                files.update(scan(part))
        except FolderTooLarge:
            too_large.append(part)
    return files, repositories, too_large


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


def scan_folder(folder, kind):
    """Returns the files, and a function that finds the paths whose files are not new when they show up later."""
    if kind == "project":
        return scan(folder), list
    if kind == "listed":
        return scan_listed(folder), lambda: ignored_paths(folder)
    files, repositories, too_large = scan_projects(folder)
    if too_large:
        warnings[folder] = "Too large to list changes by shell commands: " + ", ".join(too_large[:5])

    def not_new():
        ignored = [path for repository in repositories for path in ignored_paths(repository)]
        return ignored + [os.path.join(part, "") for part in too_large]

    return files, not_new


def differences(database, current):
    """Returns the known files, and the paths that are not the same as in the snapshot."""
    known = {row[0]: row[1:] for row in database.execute("SELECT path, size, modified, changed FROM files")}
    changed = [path for path, status in current.items() if known.get(path) != status]
    deleted = [path for path in known if path not in current]
    return known, changed, deleted


def save_file(database, path, status, content):
    database.execute("INSERT OR REPLACE INTO files VALUES (?, ?, ?, ?, ?)", (path, *status, content))


def before_command(database, call, project_folder, kind):
    now = time.time()
    database.execute("DELETE FROM commands WHERE started < ?", (now - COMMAND_EXPIRES_SECONDS,))
    # While another command runs, its changes must stay visible as differences from the snapshot
    if not database.execute("SELECT 1 FROM commands").fetchone():
        current, find_not_new = scan_folder(project_folder, kind)
        _, changed, deleted = differences(database, current)
        for path in changed:
            save_file(database, path, current[path], read_content(path, current[path][0]))
        database.executemany("DELETE FROM files WHERE path = ?", [(path,) for path in deleted])
        database.execute("DELETE FROM ignored")
        rows = [(os.fsencode(path),) for path in find_not_new()]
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


def after_command(database, call, project_folder, kind):
    command = (call.get("tool_use_id"),)
    started = database.execute("SELECT started FROM commands WHERE id = ?", command).fetchone()
    if not started:
        return  # there is no snapshot from before this command
    database.execute("DELETE FROM commands WHERE id = ?", command)

    current, _ = scan_folder(project_folder, kind)
    known, changed, deleted = differences(database, current)
    reviewed = reviewed_contents(started[0]) if changed or deleted else set()
    not_saved = []
    ignored = {row[0] for row in database.execute("SELECT path FROM ignored")}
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
        if kind != "project" and path not in known and max(current[path][1:]) / 1e9 < started[0] - 2:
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


messages = []  # Claude Code reads one JSON text, so they are shown together at the end


def show_message(text):
    messages.append(text)


warnings = {}  # by folder, shown once in a session


def show_warning(database, call, folder):
    text, session = warnings.pop(folder, None), (call.get("session_id"),)
    if text and not database.execute("SELECT 1 FROM warned WHERE session = ?", session).fetchone():
        database.execute("INSERT INTO warned VALUES (?)", session)
        show_message(text)


def listed_folders():
    """The folders of ~/.claude/review-folders that exist."""
    folders = [os.path.realpath(os.path.expanduser(line)) for line in read_list("review-folders")]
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


def handle(call, folder, kind):
    """kind: "project", "listed" or "projects" for a folder of projects"""
    event = call.get("hook_event_name")
    path = snapshot_path(folder)
    if event != "PreToolUse" and not os.path.exists(path):
        return
    try:
        with contextlib.closing(open_snapshot(path)) as database:
            try:
                if event == "PreToolUse":
                    before_command(database, call, folder, kind)
                elif event == "UserPromptSubmit":
                    database.execute("DELETE FROM commands WHERE session = ?", (call.get("session_id"),))
                else:
                    after_command(database, call, folder, kind)
            except FolderTooLarge:
                warnings[folder] = f"{folder} is too large to list changes by shell commands in the review list."
            show_warning(database, call, folder)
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
            kind = "projects" if is_folder_of_projects(folder) else "listed" if folder in listed else "project"
            handle(call, folder, kind)
        except Exception as error:  # one folder must not stop the others
            print(f"record_shell_changes.py: {folder}: {error}", file=sys.stderr)
    if messages:
        print(json.dumps({"systemMessage": "\n".join(messages)}))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # a command must never fail because of this hook
        print(f"record_shell_changes.py: {error}", file=sys.stderr)
