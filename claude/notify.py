#!/usr/bin/env python3
"""Claude Code Stop and Notification hook: tells you when Claude is done, or waits for an answer.

It does two things:
    a desktop notification   Linux: notify-send. Windows and WSL: a Windows notification through the
                             powershell.exe that comes with Windows, so nothing has to be installed.
    the terminal bell        works everywhere, also over SSH. tmux marks the window with "!", and Windows
                             Terminal its tab.

Without a way to show a desktop notification, only the bell is left. It never stops Claude: on any problem it
prints the reason to stderr. To turn it off, set CLAUDE_NOTIFY under "env" in ~/.claude/settings.json to "bell"
(only the bell) or "off".
"""
import html
import json
import os
import shutil
import subprocess
import sys

sys.dont_write_bytecode = True  # keeps __pycache__ out of the Neovim config
import record_original  # noqa: E402

WINDOWS_POWERSHELL = "System32/WindowsPowerShell/v1.0/powershell.exe"
# Windows only shows notifications of a registered app. PowerShell always is one.
WINDOWS_APP_ID = r"{1AC14E77-02E7-4E5D-B744-2EB1AE5198B7}\WindowsPowerShell\v1.0\powershell.exe"


def is_wsl():
    if os.environ.get("WSL_DISTRO_NAME"):
        return True
    try:
        with open("/proc/version", encoding="utf-8") as file:
            return "microsoft" in file.read().lower()
    except OSError:
        return False


def tmux_window():
    """The tmux session and window of this Claude, for example "work:2", or None outside tmux."""
    pane = os.environ.get("TMUX_PANE")
    if not pane or not shutil.which("tmux"):
        return None
    result = subprocess.run(
        ["tmux", "display-message", "-p", "-t", pane, "#{session_name}:#{window_index}"],
        capture_output=True, encoding="utf-8", errors="replace", timeout=2,
    )
    return result.stdout.strip() or None


def text_for(call):
    """The title and the text of the notification."""
    folder = os.path.basename(record_original.project_folder_of(call))
    try:
        window = tmux_window()
    except (OSError, subprocess.SubprocessError):
        window = None
    place = f"{folder} (tmux {window})" if window else folder
    if call.get("hook_event_name") == "Notification":
        return f"Claude needs you: {place}", call.get("message") or "Waiting for your answer"
    return f"Claude is done: {place}", "Ready for your next message"


def windows_command(title, text):
    """Shows a Windows notification. This needs Windows PowerShell: PowerShell 7 cannot load these types."""
    if os.name == "nt":
        program = os.path.join(os.environ.get("SystemRoot") or r"C:\Windows", os.path.normpath(WINDOWS_POWERSHELL))
    else:
        # WSL can be set up to leave the Windows folders out of PATH
        program = shutil.which("powershell.exe") or "/mnt/c/Windows/" + WINDOWS_POWERSHELL
    if not os.path.isfile(program):
        return None

    def as_xml(value):
        # Only ASCII and no quotes are left, so the text cannot end the PowerShell string or lose its accents
        return html.escape(" ".join(value.split())).encode("ascii", "xmlcharrefreplace").decode()

    # No double quotes in here: they do not survive the way from WSL to Windows
    xml = (
        "<toast><visual><binding template=''ToastGeneric''>"
        f"<text>{as_xml(title)}</text><text>{as_xml(text)}</text></binding></visual></toast>"
    )
    script = (
        "[void][Windows.UI.Notifications.ToastNotificationManager,Windows.UI.Notifications,ContentType=WindowsRuntime];"
        "[void][Windows.Data.Xml.Dom.XmlDocument,Windows.Data.Xml.Dom,ContentType=WindowsRuntime];"
        "$x=New-Object Windows.Data.Xml.Dom.XmlDocument;"
        f"$x.LoadXml('{xml}');"
        "$t=New-Object Windows.UI.Notifications.ToastNotification $x;"
        f"[Windows.UI.Notifications.ToastNotificationManager]::CreateToastNotifier('{WINDOWS_APP_ID}').Show($t)"
    )
    return [program, "-NoProfile", "-NonInteractive", "-Command", script]


def linux_command(title, text):
    program = shutil.which("notify-send")
    if not program or not (os.environ.get("DISPLAY") or os.environ.get("WAYLAND_DISPLAY")):
        return None
    return [program, "--app-name=Claude Code", "--", title, html.escape(text, quote=False)]


def show_on_desktop(title, text):
    """Starts the command and does not wait for it, because PowerShell can take seconds."""
    on_windows = os.name == "nt"
    command = windows_command(title, text) if on_windows or is_wsl() else linux_command(title, text)
    if not command:
        return
    options = {"creationflags": subprocess.CREATE_NO_WINDOW} if on_windows else {"start_new_session": True}
    subprocess.Popen(
        command, stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
        cwd=os.path.dirname(command[0]), **options,
    )


def main():
    call = record_original.read_call()
    mode = os.environ.get("CLAUDE_NOTIFY", "").lower()
    if mode == "off":
        return
    # Claude Code rings the bell itself: a hook has no terminal
    print(json.dumps({"terminalSequence": "\a"}), flush=True)
    if mode != "bell":
        show_on_desktop(*text_for(call))


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # a session must never fail because of this hook
        print(f"notify.py: {error}", file=sys.stderr)
