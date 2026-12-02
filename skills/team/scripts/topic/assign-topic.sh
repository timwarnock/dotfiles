#!/bin/sh
# assign-topic.sh [-m sonnet|opus|fable] <Worker> <name> — assign the topic written up in
# thoughts/topic-<name>.md to an idle worker, then restart that worker fresh on it. Manager.
#
# The worker's pane is flushed, cleared (/clear), stamped with the model, and re-instantiated
# with /team <Worker>, so the worker remembers nothing from before; its boot (get-topic.sh)
# picks the topic up. The model holds for this topic only and defaults to opus.
#
# Refuses: a worker that already holds a topic (unassign-topic.sh first — and when it holds a
# one-off the user started there, ask the user before unassigning), a topic someone holds, a
# topic with no doc, and pane 0 (the manager takes a topic itself with start-topic.sh).
set -u

usage='usage: assign-topic.sh [-m sonnet|opus|fable] <Worker> <name>'
model=opus
while getopts m: opt; do
    case $opt in
        m) model=$OPTARG ;;
        *) printf '%s\n' "$usage" >&2; exit 1 ;;
    esac
done
shift $((OPTIND - 1))
[ "$#" -eq 2 ] || { printf '%s\n' "$usage" >&2; exit 1; }

case $model in
    sonnet|opus|fable) ;;
    *) printf 'assign-topic: unknown model %s (allowed: sonnet, opus, fable)\n' "$model" >&2; exit 1 ;;
esac
[ -n "${TMUX:-}" ] || { printf 'assign-topic: not inside tmux (the worker is restarted in its pane)\n' >&2; exit 1; }

worker=$1
name=$2
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=assign-topic
. "$dir/../internal/topics.sh"

case $worker in
    *[!0-9]*) ;;
    *) printf 'assign-topic: give the worker by name (e.g. Joe), not by pane number.\n' >&2; exit 1 ;;
esac

topic_valid_name "$name" || exit 1
doc=$(topic_doc "$name")
[ -f "$doc" ] || { printf 'assign-topic: no topic doc at %s — write it there first.\n' "$doc" >&2; exit 1; }

pane=$(sh "$internal/resolve-pane.sh" "$worker") || exit 1
[ "$(tmux display-message -t "$pane" -p '#{pane_index}')" != 0 ] \
    || { printf 'assign-topic: %s is the manager (pane 0). To take a topic yourself, run start-topic.sh.\n' "$worker" >&2; exit 1; }

if held=$(topic_held_by "$worker"); then
    if [ "$(head -n 1 "$state/topics/$held/origin" 2>/dev/null)" = one-off ]; then
        printf 'assign-topic: %s holds the one-off topic "%s" the user started in that pane. Ask the user before unassigning it.\n' "$worker" "$held" >&2
    else
        printf 'assign-topic: %s already holds topic "%s". Unassign it first (unassign-topic.sh).\n' "$worker" "$held" >&2
    fi
    exit 1
fi
if owner=$(topic_owner "$name"); then
    printf 'assign-topic: topic "%s" is already held by %s.\n' "$name" "$owner" >&2
    exit 1
fi

mkdir -p "$state/topics/$name"
printf '%s\n' "$worker" > "$state/topics/$name/owner"
printf 'assigned\n' > "$state/topics/$name/origin"

sh "$internal/reinit-pane.sh" "$worker" "$model" "/team $worker" || {
    printf 'assign-topic: topic "%s" is recorded as held by %s, but %s could not be restarted. Look at that pane, then run /team %s there.\n' \
        "$name" "$worker" "$worker" "$worker" >&2
    exit 1
}

printf 'assigned topic "%s" to %s (model %s): %s\n' "$name" "$worker" "$model" "$(topic_summary "$doc")"
