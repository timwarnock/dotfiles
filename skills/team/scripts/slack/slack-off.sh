#!/bin/sh
# slack-off.sh — take THIS member's pane off Slack. Manager or worker.
#
# Run it only when the user asks ("take this off Slack", "stop syncing with Slack"). It
# marks the pane's Slack thread as archived and removes the link: nothing more is posted
# from this pane, and nothing the user writes in that thread reaches it. A pane on a shared
# thread (slack-join.sh) just stops following it: nothing is written to that thread.
#
# The work is done by slacksync.py beside this script; the comment at its top describes it.
set -u

[ "$#" -eq 0 ] || { printf 'usage: slack-off.sh\n' >&2; exit 1; }
[ -n "${TMUX_PANE:-}" ] || { printf 'slack-off: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sync="$dir/slacksync.py"
[ -f "$sync" ] || { printf 'slack-off: %s is missing\n' "$sync" >&2; exit 1; }

exec python3 "$sync" off "$TMUX_PANE"
