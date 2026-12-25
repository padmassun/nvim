#!/usr/bin/env python3
"""Claude Code status line: model, context tokens and usage limits.

Claude Code sends the session data as JSON on stdin and shows what this prints.
When Claude runs inside Neovim, CLAUDE_NVIM_STATUS_FILE names a file that gets a short
version for Neovim's own status line (see lua/plugins/claudecode.lua).
"""
import contextlib
import json
import os
import sys
import time


def short_token_count(tokens):
    if tokens >= 1_000_000:
        return f"{tokens / 1_000_000:g}M"
    return f"{tokens / 1000:.0f}k"


def limit_text(label, window):
    """For example "5h 24% (resets 14:30)"; empty when Claude Code sent no data for it."""
    if not window or window.get("used_percentage") is None:
        return ""
    text = f"{label} {window['used_percentage']:.0f}%"
    resets_at = window.get("resets_at")
    if resets_at:
        same_day = time.localtime(resets_at)[:3] == time.localtime()[:3]
        text += time.strftime(" (resets %H:%M)" if same_day else " (resets %a %H:%M)", time.localtime(resets_at))
    return text


def main():
    session = json.loads(sys.stdin.buffer.read())  # always UTF-8, also on Windows
    context = session.get("context_window") or {}
    limits = session.get("rate_limits") or {}

    # The percentage is of the auto-compact limit, which can be smaller than the model's full window
    used_tokens = context.get("total_input_tokens") or 0
    context_text = f"ctx {short_token_count(used_tokens)} {context.get('used_percentage') or 0:.0f}%"

    limit_texts = [
        limit_text("5h", limits.get("five_hour")),
        limit_text("7d", limits.get("seven_day")),
        limit_text("spend", limits.get("spend_limit")),
    ]
    model_name = (session.get("model") or {}).get("display_name", "Claude")
    print(" | ".join(text for text in [model_name, context_text, *limit_texts] if text))

    status_file = os.environ.get("CLAUDE_NVIM_STATUS_FILE")
    if status_file:
        short_texts = [context_text] + [text.split(" (")[0] for text in limit_texts if text]
        temporary_file = f"{status_file}.{os.getpid()}"
        with open(temporary_file, "w", encoding="utf-8") as file:
            file.write(" | ".join(short_texts))
        try:
            os.replace(temporary_file, status_file)
        except PermissionError:  # on Windows, while Neovim reads it: the next update comes soon
            with contextlib.suppress(OSError):
                os.remove(temporary_file)


if __name__ == "__main__":
    main()
