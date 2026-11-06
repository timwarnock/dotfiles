#!/bin/sh
# worker-states.sh — delegation-time lookup: every worker in THIS tmux window and its
# current state, so the manager can route a task to an idle worker or decide to cancel a
# busy one. Consulted when routing a task — NOT at boot (that is orient.sh) and NOT for
# history (that is list-tasks.sh). Live state only.
#
# Output: tab-separated  <pane-index>  <name>  <state>, one row per worker, where state is
# one of:
#   idle
#   working, task delegated by the manager: <task summary>
#   working, task started by the user: <task summary>
# The summary is the first line of the worker's active task. A task started by the user is
# one the user asked that worker for directly (start-task.sh) — the manager never sent it,
# so this is how the manager finds out that worker is busy and on what.
# The manager (pane 0) is not a worker and is omitted. Manager.
set -u

[ -n "${TMUX:-}" ] || { printf 'worker-states: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
state=$(sh "$dir/../internal/state-dir.sh")

tmux list-panes -t "$TMUX_PANE" -F '#{pane_index} #{@persona}' | while IFS=' ' read -r idx persona; do
    name=${persona#"[ "}
    name=${name%" ]"}
    [ -n "$name" ] && [ "$name" != "$persona" ] || continue   # pane carries no @persona
    [ "$idx" = 0 ] && continue                                # pane 0 is the manager
    if [ -f "$state/slots/$name/task" ]; then
        if [ -s "$state/slots/$name/origin" ]; then
            started="task started by the user"
        else
            started="task delegated by the manager"
        fi
        printf '%s\t%s\tworking, %s: %s\n' "$idx" "$name" "$started" "$(head -n 1 "$state/slots/$name/task")"
    else
        printf '%s\t%s\tidle\n' "$idx" "$name"
    fi
done
