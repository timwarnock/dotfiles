#!/bin/sh
# worker-states.sh — every worker in THIS tmux window and what it holds, so the manager can
# assign a topic to an idle worker. Manager. Live state only: the topics themselves are
# list-topics.sh, the finished ones list-topics.sh archive.
#
# Output: tab-separated  <pane-index>  <name>  <state>, one row per worker, where state is
#   idle
#   holds topic <name> (assigned by the manager): <summary>
#   holds topic <name> (one-off, started in that pane): <summary>
# A one-off is work the user started with that worker directly: ask the user before
# unassigning it. The manager (pane 0) is not a worker and is omitted.
set -u

[ -n "${TMUX:-}" ] || { printf 'worker-states: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=worker-states
. "$dir/../internal/topics.sh"

tmux list-panes -t "$TMUX_PANE" -F '#{pane_index} #{@persona}' | while IFS=' ' read -r idx persona; do
    name=${persona#"[ "}
    name=${name%" ]"}
    [ -n "$name" ] && [ "$name" != "$persona" ] || continue   # pane carries no @persona
    [ "$idx" = 0 ] && continue                                # pane 0 is the manager
    if topic=$(topic_held_by "$name"); then
        origin=$(head -n 1 "$state/topics/$topic/origin" 2>/dev/null)
        printf '%s\t%s\tholds topic %s (%s): %s\n' "$idx" "$name" "$topic" \
            "$(topic_origin_text "$origin")" "$(topic_summary "$(topic_doc "$topic")")"
    else
        printf '%s\t%s\tidle\n' "$idx" "$name"
    fi
done
