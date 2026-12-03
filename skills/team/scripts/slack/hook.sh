#!/bin/sh
# hook.sh — the Claude Code hook of the Slack sync (the hooks in ~/.claude/settings.json run it).
# It exits at once unless this session runs in a tmux pane that is on Slack, so every other
# session pays for one tmux lookup and nothing else. For a pane on Slack it hands the hook's
# JSON (stdin) to slacksync.py beside this file, which writes its own log. Internal.
[ -n "${TMUX_PANE:-}" ] || exit 0
thread=$(tmux display-message -p -t "$TMUX_PANE" '#{@slack_thread}' 2>/dev/null) || exit 0
[ -n "$thread" ] || exit 0
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 0
# Its output goes back to Claude Code: for a permission prompt it is the owner's answer.
exec python3 "$dir/slacksync.py" hook 2>/dev/null
