#!/bin/sh
# show-topic.sh <name|id> — show one topic in full. Manager or worker.
#
#   <name>  an open topic (held or waiting): who holds it, its worktrees, its doc path and
#           the doc. A name with no open doc falls back to its latest archived entry.
#   <id>    an archived topic, as list-topics.sh archive prints it (<when>-<name>): who held
#           it, its worktrees, the doc as it was when finished, and the holder's result.
set -u

[ "$#" -eq 1 ] || { printf 'usage: show-topic.sh <name|id>\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=show-topic
. "$dir/../internal/topics.sh"

arg=$1

# worktrees_of <file> — the recorded worktrees, one per line, or "none".
worktrees_of() {
    if [ -s "$1" ]; then
        tr '\n' ' ' < "$1"
        printf '\n'
    else
        printf 'none\n'
    fi
}

doc=$(topic_doc "$arg")
if [ ! -d "$state/archive/$arg" ] && [ -f "$doc" ]; then
    printf 'topic:     %s\n' "$arg"
    if owner=$(topic_owner "$arg"); then
        origin=$(head -n 1 "$state/topics/$arg/origin" 2>/dev/null)
        printf 'held by:   %s (%s)\n' "$owner" "$(topic_origin_text "$origin")"
    else
        printf 'held by:   nobody — waiting to be assigned or taken\n'
    fi
    printf 'worktrees: %s' "$(worktrees_of "$state/topics/$arg/worktrees")"
    printf '\ndoc:       %s\n\n' "$doc"
    cat "$doc"
    exit 0
fi

if [ -d "$state/archive/$arg" ]; then
    entry=$arg
else
    entry=$(ls -1 "$state/archive" 2>/dev/null | grep -- "^[0-9T]*-$arg\$" | sort -r | head -n 1)
fi
[ -n "${entry:-}" ] && [ -d "$state/archive/$entry" ] \
    || { printf 'show-topic: no open or archived topic: %s\n' "$arg" >&2; exit 1; }

a="$state/archive/$entry"
printf 'archived:  %s\n' "$entry"
if [ -s "$a/owner" ]; then
    printf 'held by:   %s (%s)\n' "$(head -n 1 "$a/owner")" "$(topic_origin_text "$(head -n 1 "$a/origin" 2>/dev/null)")"
else
    printf 'held by:   nobody — dropped while waiting\n'
fi
printf 'worktrees: %s' "$(worktrees_of "$a/worktrees")"
printf '\n--- topic doc, as it was when finished ---\n'
cat "$a/topic.md" 2>/dev/null || printf '(no doc archived)\n'
printf '\n--- result, from the holder ---\n'
cat "$a/result" 2>/dev/null || printf '(no result)\n'
