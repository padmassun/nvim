#!/usr/bin/env python3
"""Connects this Neovim config to Claude Code. Safe to run again, for example after an update.

It works on Linux, WSL, macOS and Windows, and changes two things:
    ~/.claude/settings.json       adds the hooks for the review list, the folder warning and the
                                  notifications, the status line, and DEFAULTS
    ~/.local/bin/claude-review    starts claude_review.py (on Windows: claude-review.cmd)

Everything else in settings.json stays as it is, and a backup is made before a change. This repository
is public, so keep private settings (tokens, servers, work folders) in ~/.claude and not in this file.
"""
import json
import os
import re
import shlex
import shutil
import sys
import time
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parent
CLAUDE_FOLDER = Path(os.environ.get("CLAUDE_CONFIG_DIR") or Path.home() / ".claude")
COMMAND_FOLDER = Path.home() / ".local" / "bin"
ON_WINDOWS = os.name == "nt"

# Only used for settings that are not set yet
DEFAULTS = {
    "theme": "dark",
    "spinnerTipsEnabled": False,
    "permissions": {"defaultMode": "acceptEdits"},  # edit first, review later with <Leader>al
}

# (event, tools, script, timeout in seconds)
HOOKS = [
    ("PreToolUse", "Edit|Write|NotebookEdit", "record_original.py", 10),
    ("PreToolUse", "Bash|PowerShell", "record_shell_changes.py", 60),
    ("PostToolUse", "Bash|PowerShell", "record_shell_changes.py", 60),
    ("PostToolUseFailure", "Bash|PowerShell", "record_shell_changes.py", 60),
    ("UserPromptSubmit", None, "record_shell_changes.py", 60),
    ("SessionStart", "startup|resume", "check_folder.py", 10),
    ("PreToolUse", "AskUserQuestion|ExitPlanMode", "record_plan.py", 10),
    ("Stop", None, "record_plan.py", 10),
    ("Stop", None, "notify.py", 10),
    # Not "idle_prompt": that comes a minute after Stop, for the same answer
    ("Notification", "permission_prompt|elicitation_dialog|elicitation_url_dialog|agent_needs_input", "notify.py", 10),
]
HOOK_SCRIPTS = {script for _, _, script, _ in HOOKS}


def shell_command_for(script):
    """The shell command for a script, on Linux and macOS with "~" when it is in the home folder."""
    if ON_WINDOWS:
        # Claude Code runs this in Git Bash or PowerShell. Both accept a quoted path with "/" as an
        # argument, but PowerShell does not run a quoted program.
        python = Path(sys.executable).as_posix()
        if not re.fullmatch(r"[\w:/.~-]+", python):
            python = "python"
        return f'{python} "{(SCRIPTS / script).as_posix()}"'
    path = SCRIPTS / script
    try:
        return "python3 ~/" + shlex.quote(str(path.relative_to(Path.home().resolve())))
    except ValueError:
        return "python3 " + shlex.quote(str(path))


def hook_for(script, timeout):
    if ON_WINDOWS:  # with "args", Claude Code starts Python itself, without a shell
        command = {"command": sys.executable, "args": [str(SCRIPTS / script)]}
    else:
        command = {"command": shell_command_for(script)}
    return {"type": "command", **command, "timeout": timeout}


def is_our_hook(hook):
    words = [hook.get("command") or "", *(hook.get("args") or [])]
    return any(re.split(r"[/\\]", word.rstrip("'\""))[-1] in HOOK_SCRIPTS for word in words)


def remove_our_hooks(hooks):
    """Removes the hooks of an earlier run, which can have another path. Other hooks stay."""
    for event, groups in list(hooks.items()):
        kept_groups = []
        for group in groups:
            other_hooks = [hook for hook in group.get("hooks", []) if not is_our_hook(hook)]
            if len(other_hooks) == len(group.get("hooks", [])):
                kept_groups.append(group)
            elif other_hooks:
                kept_groups.append({**group, "hooks": other_hooks})
        if kept_groups:
            hooks[event] = kept_groups
        else:
            del hooks[event]


def add_hooks(settings):
    hooks = settings.setdefault("hooks", {})
    remove_our_hooks(hooks)
    for event, tools, script, timeout in HOOKS:
        group = {"matcher": tools} if tools else {}
        group["hooks"] = [hook_for(script, timeout)]
        hooks.setdefault(event, []).append(group)


def add_status_line(settings):
    command = shell_command_for("statusline.py")
    current = settings.get("statusLine")
    our_script = (SCRIPTS / "statusline.py").as_posix()
    if current and current.get("command") != command and our_script not in current.get("command", ""):
        print(f"status line: kept yours. For the usage in Neovim's status line, set its command to: {command}")
        return
    settings["statusLine"] = {**(current or {}), "type": "command", "command": command}


def add_defaults(settings, defaults):
    for name, value in defaults.items():
        if isinstance(value, dict):
            add_defaults(settings.setdefault(name, {}), value)
        else:
            settings.setdefault(name, value)


def update_settings():
    settings_file = CLAUDE_FOLDER / "settings.json"
    before = settings_file.read_text(encoding="utf-8") if settings_file.exists() else ""
    try:
        settings = json.loads(before or "{}")
    except json.JSONDecodeError as error:
        sys.exit(f"{settings_file} is not valid JSON, nothing was changed: {error}")

    add_hooks(settings)
    add_status_line(settings)
    add_defaults(settings, DEFAULTS)
    if before and settings == json.loads(before):
        print(f"{settings_file}: no change")
        return

    CLAUDE_FOLDER.mkdir(parents=True, exist_ok=True)
    if before:
        backup = settings_file.with_name("settings.json.bak-" + time.strftime("%Y%m%d-%H%M%S"))
        shutil.copy2(settings_file, backup)
        print(f"backup: {backup}")
    settings_file.write_text(json.dumps(settings, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"{settings_file}: updated")


def add_review_command():
    target = SCRIPTS / "claude_review.py"
    command_file = COMMAND_FOLDER / ("claude-review.cmd" if ON_WINDOWS else "claude-review")
    if ON_WINDOWS:
        content = f'@"{sys.executable}" "{target}" %*\n'
        is_done = command_file.exists() and command_file.read_text(encoding="oem") == content
        is_ours = command_file.exists() and target.name in command_file.read_text(encoding="oem")
    else:
        is_done = command_file.is_symlink() and command_file.resolve() == target
        is_ours = command_file.is_symlink()
    if is_done:
        print(f"{command_file}: no change")
    elif command_file.exists() and not is_ours:
        print(f"{command_file}: kept, something else is already there")
        return
    else:
        COMMAND_FOLDER.mkdir(parents=True, exist_ok=True)
        command_file.unlink(missing_ok=True)
        if ON_WINDOWS:
            command_file.write_text(content, encoding="oem")
        else:
            command_file.symlink_to(target)
        print(f"{command_file}: added")
    path_folders = [os.path.normcase(folder.rstrip("/\\")) for folder in os.environ.get("PATH", "").split(os.pathsep)]
    if os.path.normcase(str(COMMAND_FOLDER)) not in path_folders:
        print(f"Add {COMMAND_FOLDER} to your PATH to use claude-review")


if __name__ == "__main__":
    if sys.version_info < (3, 10):
        sys.exit("This needs Python 3.10 or newer")
    if len(sys.argv) > 1:
        sys.exit(__doc__)
    update_settings()
    add_review_command()
