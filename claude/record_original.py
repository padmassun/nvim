#!/usr/bin/env python3
"""Claude Code PreToolUse hook: keeps a copy of each file before Claude first edits it.

Neovim compares these copies with the current files to list what Claude changed in a session
(lua/user/claude_review.lua). It works in any folder, with or without git.

Layout, for each session:
    ~/.cache/claude-changes/<session id>/session.json   the folder that Claude was started in
    ~/.cache/claude-changes/<session id>/<hash>.json    path of the file, and whether it existed
    ~/.cache/claude-changes/<session id>/<hash>.orig    the original content (only if it existed)

It never blocks an edit: on any problem it prints the reason to stderr and lets Claude continue.
"""
import hashlib
import json
import os
import shutil
import sys
import time

CACHE_FOLDER = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "claude-changes")
KEEP_DAYS = 14
LARGEST_FILE_BYTES = 20 * 1024 * 1024


def delete_old_sessions():
    oldest_allowed = time.time() - KEEP_DAYS * 24 * 3600
    for session in os.scandir(CACHE_FOLDER):
        if session.is_dir(follow_symlinks=False) and session.stat().st_mtime < oldest_allowed:
            shutil.rmtree(session.path, ignore_errors=True)


def write_json(path, data):
    temporary_path = f"{path}.{os.getpid()}.tmp"
    with open(temporary_path, "w", encoding="utf-8") as file:
        json.dump(data, file)
    os.replace(temporary_path, path)


def main():
    call = json.load(sys.stdin)
    tool_input = call.get("tool_input") or {}
    file_path = tool_input.get("file_path") or tool_input.get("notebook_path")
    session_id = os.path.basename(call.get("session_id") or "")
    if not file_path or not session_id:
        return
    file_path = os.path.realpath(os.path.join(call.get("cwd") or os.getcwd(), os.path.expanduser(file_path)))

    os.umask(0o077)  # the copies can hold private content, so only this user may read them
    session_folder = os.path.join(CACHE_FOLDER, session_id)
    if not os.path.isdir(session_folder):
        os.makedirs(session_folder, exist_ok=True)
        delete_old_sessions()
    session_file = os.path.join(session_folder, "session.json")
    if not os.path.exists(session_file):
        project_folder = os.environ.get("CLAUDE_PROJECT_DIR") or call.get("cwd") or os.getcwd()
        write_json(session_file, {"folder": os.path.realpath(project_folder)})

    record = os.path.join(session_folder, hashlib.sha1(file_path.encode()).hexdigest())
    if os.path.exists(record + ".json"):
        return  # already recorded: only the content before the first edit counts
    existed = os.path.isfile(file_path)
    if existed:
        if os.path.getsize(file_path) > LARGEST_FILE_BYTES:
            return
        shutil.copyfile(file_path, record + ".orig")
    # Written last, so that a record without its copy never shows up in Neovim
    write_json(record + ".json", {"path": file_path, "existed": existed})


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # an edit must never fail because of this hook
        print(f"record_original.py: {error}", file=sys.stderr)
