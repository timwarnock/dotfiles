#!/bin/sh
# start-topic.sh <name> — take the topic written up in thoughts/topic-<name>.md as THIS
# member's own. Manager or worker.
#
# Two uses, one script:
#   - a worker the user asks for work directly: a one-off topic, started in that pane, with a
#     red status-line badge. It shows as held in list-topics.sh and worker-states.sh exactly
#     like an assigned topic.
#   - the manager (pane 0) taking a topic itself — a split it confirmed while idle, or work
#     the user asked it for: recorded as assigned (green badge), shown in list-topics.sh.
#
# Refuses: a member that already holds a topic, a topic someone holds, a topic with no doc.
set -u

[ "$#" -eq 1 ] || { printf 'usage: start-topic.sh <name>\n' >&2; exit 1; }

name=$1
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=start-topic
. "$dir/../internal/topics.sh"

me=$(sh "$internal/whoami.sh") || exit 1
topic_valid_name "$name" || exit 1
doc=$(topic_doc "$name")
[ -f "$doc" ] || { printf 'start-topic: no topic doc at %s — write it there first.\n' "$doc" >&2; exit 1; }

if held=$(topic_held_by "$me"); then
    printf 'start-topic: you already hold topic "%s". Only one topic at a time.\n' "$held" >&2
    exit 1
fi
if owner=$(topic_owner "$name"); then
    printf 'start-topic: topic "%s" is already held by %s.\n' "$name" "$owner" >&2
    exit 1
fi

origin=one-off
topic_is_manager && origin=assigned

mkdir -p "$state/topics/$name"
printf '%s\n' "$me" > "$state/topics/$name/owner"
printf '%s\n' "$origin" > "$state/topics/$name/origin"
topic_own_pane && topic_badge "$TMUX_PANE" "$name" "$origin"

printf 'started topic "%s" (%s): %s\n' "$name" "$origin" "$(topic_summary "$doc")"
printf 'Doc: %s — keep it current. Only the user decides when the topic is done.\n' "$doc"
