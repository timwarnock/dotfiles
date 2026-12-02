#!/bin/sh
# unassign-topic.sh <Name> — take a topic off the member holding it. Manager.
#
#   a worker   its topic goes back to waiting, then the worker is restarted idle
#   yourself   (the manager's own name) your own topic goes back to waiting; your pane is
#              left alone
#
# The topic is not finished: its doc stays in thoughts/ and its recorded worktrees stay with
# it, so it waits to be assigned again (assign-topic.sh) or taken (start-topic.sh). Only the
# user decides a topic is done; that is finish-topic.sh, run by whoever holds it.
set -u

[ "$#" -eq 1 ] || { printf 'usage: unassign-topic.sh <Name>\n' >&2; exit 1; }
[ -n "${TMUX:-}" ] || { printf 'unassign-topic: not inside tmux (the worker is restarted in its pane)\n' >&2; exit 1; }

member=$1
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=unassign-topic
. "$dir/../internal/topics.sh"

case $member in
    *[!0-9]*) ;;
    *) printf 'unassign-topic: give the member by name (e.g. Joe), not by pane number.\n' >&2; exit 1 ;;
esac
pane=$(sh "$internal/resolve-pane.sh" "$member") || exit 1
held=$(topic_held_by "$member") || { printf 'unassign-topic: %s holds no topic.\n' "$member" >&2; exit 1; }

rm -f "$state/topics/$held/owner" "$state/topics/$held/origin"
topic_unbadge "$pane"
# Restart a worker idle; never the manager's own pane (pane 0), which is running this script.
if [ "$(tmux display-message -t "$pane" -p '#{pane_index}')" != 0 ]; then
    sh "$internal/reinit-pane.sh" "$member" opus "/team $member" || true
fi

printf 'unassigned topic "%s" from %s. It is waiting: %s\n' "$held" "$member" "$(topic_doc "$held")"
