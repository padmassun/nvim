#!/usr/bin/env python3
"""Review the files that Claude changed, from a terminal.

It does the same as the review list in Neovim (lua/user/claude_review.lua and claude_history.lua),
with the same files, so both can be used on the same changes:
    ~/.cache/claude-changes/<session id>/                 what Claude changed (see record_original.py)
    ~/.cache/claude-changes/<session id>/history/         accepted and rejected changes, for undo

Accepting a change makes it part of the original, and rejecting it puts the original text back in
the file. When both are equal, nothing is left to review and the record is deleted.
"""
import argparse
import contextlib
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import time
from dataclasses import dataclass

sys.dont_write_bytecode = True  # keeps __pycache__ out of the Neovim config
sys.path.insert(0, os.path.dirname(os.path.realpath(__file__)))
from record_original import CACHE_FOLDER, write_json  # noqa: E402

RED, GREEN, CYAN, BOLD, RESET = "\033[31m", "\033[32m", "\033[36m", "\033[1m", "\033[0m"


class ReviewError(Exception):
    """A problem to show to the user, without a traceback."""


@dataclass
class State:
    """A file at one moment. The contents are None when the file did not or does not exist."""

    original: bytes | None
    current: bytes | None
    mode: int | None


@dataclass
class OpenFile:
    path: str
    records_folder: str
    record_file: str
    state: State

    @property
    def status(self):
        if self.state.original is None:
            return "new"
        return "deleted" if self.state.current is None else "changed"


@dataclass
class Change:
    """One block of changed lines. The numbers count from 0, and the ends are not included."""

    original_start: int
    original_end: int
    current_start: int
    current_end: int


# ---------------------------------------------------------------- files


def read_file(path):
    try:
        with open(path, "rb") as file:
            return file.read()
    except (FileNotFoundError, IsADirectoryError, NotADirectoryError):
        return None


def read_json(path):
    try:
        with open(path, encoding="utf-8", errors="surrogateescape") as file:
            return json.load(file)
    except (OSError, ValueError):
        return None


def write_file(path, content, mode=None):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    is_new = not os.path.exists(path)
    with open(path, "wb") as file:
        file.write(content)
    if is_new and mode is not None:
        os.chmod(path, mode)


def write_private_file(path, content):
    """For the copies in the cache: they can hold private content, so only this user may read them."""
    binary = getattr(os, "O_BINARY", 0)  # without it, Windows changes the line breaks
    with open(os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC | binary, 0o600), "wb") as file:
        file.write(content)


def delete_if_present(path):
    with contextlib.suppress(FileNotFoundError):
        os.remove(path)


def original_file_of(record_file):
    return record_file.removesuffix(".json") + ".orig"


def state_of(path, record_file):
    """Returns None when the copy of the original is missing."""
    current = read_file(path)
    mode = os.stat(path).st_mode & 0o7777 if current is not None else None
    record = read_json(record_file)
    if record is None:
        return State(current, current, mode)
    if not record.get("existed"):
        return State(None, current, mode)
    original = read_file(original_file_of(record_file))
    return None if original is None else State(original, current, mode)


def recorded_time(record_file):
    """When the record was made. Neovim sorts the records of several sessions by it."""
    return os.stat(record_file).st_mtime if os.path.exists(record_file) else None


def save_state(path, record_file, before, after, recorded=None):
    """Writes the file and its record. recorded: the time of a record that comes back."""
    recorded = recorded_time(record_file) or recorded
    if after.current != before.current:
        if after.current is None:
            os.remove(path)
        else:
            write_file(path, after.current, after.mode)
    if after.original == after.current:
        delete_if_present(record_file)
        delete_if_present(original_file_of(record_file))
        return
    # The record last, so that a record without its copy never shows up
    if after.original is not None:
        write_private_file(original_file_of(record_file), after.original)
    write_json(record_file, {"path": path, "existed": after.original is not None})
    if recorded:
        os.utime(record_file, (recorded, recorded))


# ---------------------------------------------------------------- sessions and open files


def is_in_folder(path, folder):
    path, folder = os.path.normcase(path), os.path.normcase(folder)  # Windows ignores upper and lower case
    return path == folder or path.startswith(folder.rstrip(os.sep) + os.sep)


def sessions(folder):
    """Returns [(records folder, folder where Claude started)], the newest first.

    With a folder: only sessions that were started in it, above it or below it.
    """
    found = []
    if not os.path.isdir(CACHE_FOLDER):
        return found
    for entry in os.scandir(CACHE_FOLDER):
        info = read_json(os.path.join(entry.path, "session.json"))
        if not info:
            continue
        is_related = folder and (is_in_folder(info["folder"], folder) or is_in_folder(folder, info["folder"]))
        if folder and not is_related and not open_files(entry.path, folder):
            continue
        found.append((entry.stat().st_mtime, entry.path, info["folder"]))
    return [(path, started_in) for _, path, started_in in sorted(found, reverse=True)]


def open_files(records_folder, folder):
    files = []
    for name in os.listdir(records_folder):
        if not name.endswith(".json") or name == "session.json":
            continue
        record_file = os.path.join(records_folder, name)
        record = read_json(record_file)
        if not record or not record.get("path") or (folder and not is_in_folder(record["path"], folder)):
            continue
        state = state_of(record["path"], record_file)
        if state and state.original != state.current:
            files.append(OpenFile(record["path"], records_folder, record_file, state))
    return sorted(files, key=lambda file: file.path)


# ---------------------------------------------------------------- changes in one file


def is_binary(state):
    return b"\0" in (state.original or b"") or b"\0" in (state.current or b"")


def split_lines(content):
    return content.splitlines(keepends=True) if b"\r" not in content else _split_at_line_feeds(content)


def _split_at_line_feeds(content):
    """splitlines() would also split at a lone carriage return."""
    lines = content.split(b"\n")
    return [line + b"\n" for line in lines[:-1]] + ([lines[-1]] if lines[-1] else [])


def run_git_on_texts(command, texts, accepted_codes):
    """Runs a git command on temporary files with these texts. Returns its output, or None."""
    with tempfile.TemporaryDirectory() as folder:
        paths = []
        for index, text in enumerate(texts):
            paths.append(os.path.join(folder, str(index)))
            write_private_file(paths[-1], text)
        # With autocrlf, which is common on Windows, git would not see changed line endings
        command = ["git", "-c", "core.autocrlf=false", *command, *paths]
        result = subprocess.run(command, cwd=folder, capture_output=True, check=False)
    return result.stdout if result.returncode in accepted_codes else None


def changes_of(state):
    """The blocks of changed lines. A new, deleted or binary file is one change."""
    if state.original is None or state.current is None or is_binary(state):
        return [Change(0, len(split_lines(state.original or b"")), 0, len(split_lines(state.current or b"")))]
    output = run_git_on_texts(
        ["diff", "--no-index", "--no-color", "--no-ext-diff", "--text", "-U0"],
        [state.original, state.current],
        accepted_codes=(0, 1),
    )
    if output is None:
        raise ReviewError("git could not compare the file")
    changes = []
    for line in output.split(b"\n"):
        if not line.startswith(b"@@ "):
            continue
        numbers = []
        for part in line.split()[1:3]:
            first, _, count = part[1:].partition(b",")
            count = int(count) if count else 1
            start = int(first) - 1 if count else int(first)  # without lines, it is the line before the gap
            numbers += [start, start + count]
        changes.append(Change(*numbers))
    return changes


def answer_one_change(state, change, accept):
    """Returns the state after accepting or rejecting one change."""
    if state.original is None or state.current is None or is_binary(state):
        return answer_whole_file(state, accept)
    original, current = split_lines(state.original), split_lines(state.current)
    if accept:
        original[change.original_start : change.original_end] = current[change.current_start : change.current_end]
        return State(b"".join(original), state.current, state.mode)
    current[change.current_start : change.current_end] = original[change.original_start : change.original_end]
    return State(state.original, b"".join(current), state.mode)


def answer_whole_file(state, accept):
    if accept:
        return State(state.current, state.current, state.mode)
    return State(state.original, state.original, state.mode)


# ---------------------------------------------------------------- history and undo


def new_id():
    """A time in microseconds, as in claude_history.lua. Never the same one twice."""
    new_id.last = max(time.time_ns() // 1000, new_id.last + 1)
    return str(new_id.last)


new_id.last = 0


def content_hash(content):
    return None if content is None else hashlib.sha256(content).hexdigest()


def save_answer(file, after, accept, line, whole_file, group, recorded):
    history_folder = os.path.join(file.records_folder, "history")
    os.makedirs(os.path.join(history_folder, "content"), mode=0o700, exist_ok=True)

    def saved(state):
        for content in (state.original, state.current):
            if content is not None:
                path = os.path.join(history_folder, "content", content_hash(content))
                if not os.path.exists(path):
                    write_private_file(path, content)
        # Without the empty values, because Lua reads null as a value
        values = {"original": content_hash(state.original), "current": content_hash(state.current), "mode": state.mode}
        return {name: value for name, value in values.items() if value is not None}

    answer_id = new_id()
    entry = {
        "time": int(time.time()),
        "path": file.path,
        "record_name": os.path.basename(file.record_file),
        "accepted": accept,
        "whole_file": whole_file,
        "line": line,
        "group": group or answer_id,
        "before": {**saved(file.state), "recorded": recorded},
        "after": saved(after),
    }
    write_json(os.path.join(history_folder, answer_id + ".json"), entry)


def answer(file, accept, change=None, group=None):
    """Accepts or rejects one change or the whole file. Returns the state after it."""
    if state_of(file.path, file.record_file) != file.state:
        raise ReviewError(f"{show_path(file.path)}: the file changed in the meantime, try again")
    after = answer_one_change(file.state, change, accept) if change else answer_whole_file(file.state, accept)
    recorded = recorded_time(file.record_file)
    save_state(file.path, file.record_file, file.state, after)
    line = change.current_start + 1 if change else 1
    save_answer(file, after, accept, line, change is None, group, recorded)
    file.state = after
    return after


def history(folder):
    """All answers, the newest first."""
    entries = []
    for records_folder, _ in sessions(folder):
        history_folder = os.path.join(records_folder, "history")
        if not os.path.isdir(history_folder):
            continue
        for name in os.listdir(history_folder):
            entry = read_json(os.path.join(history_folder, name)) if name.endswith(".json") else None
            if entry and entry.get("path") and (not folder or is_in_folder(entry["path"], folder)):
                entry["id"] = name.removesuffix(".json")
                entry["file"] = os.path.join(history_folder, name)
                entry["record_file"] = os.path.join(records_folder, entry["record_name"])
                entries.append(entry)
    return sorted(entries, key=lambda entry: entry["id"], reverse=True)


def load_state(entry, name):
    def load(content_name):
        if content_name is None:
            return None
        content = read_file(os.path.join(os.path.dirname(entry["file"]), "content", content_name))
        if content is None:
            raise ReviewError(f"{show_path(entry['path'])}: the saved content is missing")
        return content

    saved = entry[name] or {}  # Neovim writes an empty one as a list
    return State(load(saved.get("original")), load(saved.get("current")), saved.get("mode"))


def take_back(text, after, before, path):
    """Takes the step from "after" back to "before" out of a text that can have other changes too."""
    if text == after:
        return before
    if before == after:
        return text
    merged = None
    if None not in (text, after, before):
        merged = run_git_on_texts(["merge-file", "-p"], [text, after, before], accepted_codes=(0,))
    if merged is None:
        raise ReviewError(f"{show_path(path)}: cannot undo, the same lines were changed again after your answer")
    return merged


def undo(entry):
    if entry.get("undone"):
        raise ReviewError(f"{show_path(entry['path'])}: this was already undone")
    before, after = load_state(entry, "before"), load_state(entry, "after")
    now = state_of(entry["path"], entry["record_file"])
    if now is None:
        raise ReviewError(f"{show_path(entry['path'])}: the saved original is missing")
    result = State(
        take_back(now.original, after.original, before.original, entry["path"]),
        take_back(now.current, after.current, before.current, entry["path"]),
        before.mode,
    )
    save_state(entry["path"], entry["record_file"], now, result, entry["before"].get("recorded"))

    saved = read_json(entry["file"])
    saved["undone"] = int(time.time())
    if result.current is not None:
        saved["undone_current"] = content_hash(result.current)  # for record_shell_changes.py
    write_json(entry["file"], saved)


# ---------------------------------------------------------------- showing


def color(text, code):
    return f"{code}{text}{RESET}" if sys.stdout.isatty() and "NO_COLOR" not in os.environ else text


def show_path(path):
    """Relative to the current folder, for files in it. The recorded paths have no symbolic links."""
    folder = os.path.realpath(os.getcwd())
    return os.path.relpath(path, folder) if is_in_folder(path, folder) else path


def text_of(line):
    """Without control characters, because a file could change the terminal with them."""
    text = line.decode("utf-8", errors="replace").rstrip("\r\n")
    return "".join(character if character.isprintable() or character == "\t" else "?" for character in text)


def print_change(file, change, number, count):
    title = f"change {number} of {count}, line {change.current_start + 1}"
    print(color(f"@@ {title} @@", CYAN))
    if is_binary(file.state):
        print("Binary file")
        return
    original, current = split_lines(file.state.original or b""), split_lines(file.state.current or b"")
    for line in current[max(change.current_start - 3, 0) : change.current_start]:
        print(" " + text_of(line))
    for line in original[change.original_start : change.original_end]:
        print(color("-" + text_of(line), RED))
    for line in current[change.current_start : change.current_end]:
        print(color("+" + text_of(line), GREEN))
    for line in current[change.current_end : change.current_end + 3]:
        print(" " + text_of(line))


def print_file(file, wanted_numbers=None):
    changes = changes_of(file.state)
    print(color(f"{file.status}: {show_path(file.path)}", BOLD))
    for number, change in enumerate(changes, 1):
        if not wanted_numbers or number in wanted_numbers:
            print_change(file, change, number, len(changes))
    print()


def count_text(count, word):
    return f"{count} {word}" if count == 1 else f"{count} {word}s"


# ---------------------------------------------------------------- commands


def files_by_session(options):
    result = []
    for records_folder, started_in in sessions(options.folder):
        session_id = os.path.basename(records_folder)
        if options.session and not session_id.startswith(options.session):
            continue
        files = open_files(records_folder, options.folder)
        if files:
            result.append((session_id, started_in, files))
    return result


def all_open_files(options):
    return [file for _, _, files in files_by_session(options) for file in files]


def select_files(options):
    files = all_open_files(options)
    if options.all:
        if options.files:
            raise ReviewError("Give files or --all, not both")
        return files
    if not options.files:
        raise ReviewError("Which files? Give their numbers or paths, or --all")
    selected = []
    for wanted in options.files:
        if wanted.isdigit() and not os.path.exists(wanted):
            if not 1 <= int(wanted) <= len(files):
                raise ReviewError(f"There is no file {wanted} in the list")
            matches = [files[int(wanted) - 1]]
        else:
            path = os.path.realpath(wanted)
            matches = [file for file in files if file.path == path]
            if not matches:
                raise ReviewError(f"{wanted}: no open changes")
            if len(matches) > 1:
                raise ReviewError(f"{wanted}: changed in {len(matches)} sessions, choose one with --session")
        selected += [file for file in matches if file not in selected]
    return selected


def command_status(options):
    groups = files_by_session(options)
    if not groups:
        print("No changes to review from Claude" + ("" if options.everywhere else " in this folder"))
        return
    number = 0
    for session_id, started_in, files in groups:
        print(color(f"Session {session_id[:8]}, started in {started_in}: {count_text(len(files), 'file')}", BOLD))
        for file in files:
            number += 1
            change_count = count_text(len(changes_of(file.state)), "change")
            print(f"{number:4}  {file.status:8} {show_path(file.path)}  ({change_count})")


def command_diff(options):
    options.all = options.all or not options.files
    for file in select_files(options):
        print_file(file, options.change)


def confirm(question, options):
    if options.yes:
        return True
    if not sys.stdin.isatty():
        raise ReviewError(f"{question} Add --yes to confirm.")
    return input(f"{question} [y/N] ").strip().lower() in ("y", "yes")


def command_answer(options):
    accept = options.command == "accept"
    files = select_files(options)
    if not files:
        print("Nothing to answer")
        return
    verb = "Accepted" if accept else "Rejected"

    if options.change:
        if len(files) != 1:
            raise ReviewError("--change works for one file at a time")
        file = files[0]
        changes = changes_of(file.state)
        for number in sorted(set(options.change), reverse=True):  # from the end, so that the numbers stay right
            if not 1 <= number <= len(changes):
                raise ReviewError(f"{show_path(file.path)} has no change {number}")
        for number in sorted(set(options.change), reverse=True):
            answer(file, accept, changes[number - 1])
            print(f"{verb} change {number} of {show_path(file.path)}")
        return

    if not accept:
        new_count = sum(file.status == "new" for file in files)
        question = f"Restore the originals of {len(files) - new_count} and delete {new_count} files that Claude created?"
        if not confirm(question, options):
            return
    group = new_id()  # undo takes these back together
    for file in files:
        answer(file, accept, group=group)
        print(f"{verb} {show_path(file.path)}")


def command_history(options):
    entries = history(options.folder)
    if not entries:
        print("You have not accepted or rejected anything here yet")
    for entry in entries[: options.count]:
        result = "undone" if entry.get("undone") else "accepted" if entry["accepted"] else "rejected"
        place = "whole file" if entry["whole_file"] else f"line {entry['line']}"
        moment = time.strftime("%d %b %H:%M", time.localtime(entry["time"]))
        print(f"{entry['id']}  {moment}  {result:8} {show_path(entry['path'])}  {place}")


def undo_all(entries):
    """Returns True when all were undone."""
    all_undone = True
    for entry in entries:
        try:
            undo(entry)
        except ReviewError as error:
            print(error, file=sys.stderr)
            all_undone = False
        else:
            what = "accept" if entry["accepted"] else "reject"
            place = "" if entry["whole_file"] else f", line {entry['line']}"
            print(f"Undid: {what} of {show_path(entry['path'])}{place}")
    return all_undone


def last_answers(folder):
    """The last answer that is not undone, which is several files after answering them together."""
    entries = [entry for entry in history(folder) if not entry.get("undone")]
    return [entry for entry in entries if entry["group"] == entries[0]["group"]]


def command_undo(options):
    if options.ids:
        by_id = {entry["id"]: entry for entry in history(options.folder)}
        for wanted in options.ids:
            if wanted not in by_id:
                raise ReviewError(f"There is no answer {wanted} (see: claude-review history)")
        entries = [by_id[wanted] for wanted in options.ids]
    else:
        entries = last_answers(options.folder)
        if not entries:
            raise ReviewError("Nothing to undo")
    if not undo_all(entries):
        raise ReviewError("Not everything was undone")


HELP_FOR_KEYS = """a  accept this change        A  accept the rest of this file
r  reject this change        R  reject the rest of this file
s  skip this change          S  skip the rest of this file
u  undo the last answer      q  quit"""


def command_review(options):
    """Goes through all open changes and asks for each one."""
    if not sys.stdin.isatty():
        raise ReviewError("This needs a terminal. Use status, diff, accept and reject instead.")
    options.all = not options.files
    for selected in select_files(options):
        file, skipped = selected, 0
        while True:
            state = state_of(file.path, file.record_file)
            if state is None or state.original == state.current:
                break
            file.state = state
            changes = changes_of(state)
            if skipped >= len(changes):
                break
            change = changes[skipped]
            print(color(f"\n{file.status}: {show_path(file.path)}", BOLD))
            print_change(file, change, skipped + 1, len(changes))
            key = input("a accept, r reject, s skip, u undo, q quit, ? help: ").strip()
            if key in ("a", "r"):
                answer(file, key == "a", change)
            elif key in ("A", "R"):
                group = new_id()
                for rest in reversed(changes[skipped:]):
                    answer(file, key == "A", rest, group)
            elif key == "s":
                skipped += 1
            elif key == "S":
                break
            elif key == "u":
                entries = last_answers(options.folder)
                if entries:
                    undo_all(entries)
                    skipped = 0
                    if entries[0]["path"] != file.path:
                        print("That file is open again. Run claude-review once more to see it.")
                else:
                    print("Nothing to undo")
            elif key == "q":
                return
            else:
                print(HELP_FOR_KEYS)
    left = len(all_open_files(options))
    print(f"\n{count_text(left, 'file')} left to review" if left else "\nAll changes are reviewed")


def parse_arguments():
    common = argparse.ArgumentParser(add_help=False)
    common.add_argument("--everywhere", action="store_true", help="all folders, not only the current one")
    common.add_argument("--session", help="only this session (the first characters of its id)")
    selection = argparse.ArgumentParser(add_help=False)
    selection.add_argument("files", nargs="*", help="numbers from the status list, or paths")
    selection.add_argument("--all", action="store_true", help="all files in the status list")
    changes = argparse.ArgumentParser(add_help=False)
    changes.add_argument("--change", type=int, nargs="+", metavar="N", help="only these changes of one file (see diff)")

    parser = argparse.ArgumentParser(prog="claude-review", description="Review the files that Claude changed.")
    commands = parser.add_subparsers(dest="command", metavar="command")
    commands.add_parser("status", parents=[common], help="list the files that are not reviewed yet (the default)")
    commands.add_parser("diff", parents=[common, selection, changes], help="show the changes, with their numbers")
    commands.add_parser("review", parents=[common, selection], help="go through the changes one by one")
    commands.add_parser("accept", parents=[common, selection, changes], help="keep files or changes")
    reject = commands.add_parser("reject", parents=[common, selection, changes], help="put the original back")
    reject.add_argument("--yes", action="store_true", help="do not ask for confirmation")
    history_command = commands.add_parser("history", parents=[common], help="show what you accepted and rejected")
    history_command.add_argument("-n", dest="count", type=int, default=30, help="how many (default: 30)")
    undo_command = commands.add_parser("undo", parents=[common], help="undo the last answer, or those with these ids")
    undo_command.add_argument("ids", nargs="*", help="ids from the history")
    arguments = sys.argv[1:]
    if not arguments or arguments[0] in ("--everywhere", "--session"):
        arguments = ["status", *arguments]
    options = parser.parse_args(arguments)
    options.folder = None if options.everywhere else os.path.realpath(os.getcwd())
    return options


def main():
    commands = {
        "status": command_status,
        "diff": command_diff,
        "review": command_review,
        "accept": command_answer,
        "reject": command_answer,
        "history": command_history,
        "undo": command_undo,
    }
    sys.stdout.reconfigure(errors="replace")  # a Windows console cannot show every character
    if os.name == "nt":
        os.system("")  # turns on colors in older Windows consoles
    options = parse_arguments()
    try:
        commands[options.command](options)
    except (ReviewError, OSError) as error:
        print(f"claude-review: {error}", file=sys.stderr)
        return 1
    except (KeyboardInterrupt, EOFError):
        print()
        return 130
    return 0


if __name__ == "__main__":
    sys.exit(main())
