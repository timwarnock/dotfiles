#!/bin/sh
# drop-topic.sh <name> — archive a waiting topic that will not be worked: a split the user
# decided is not a separate topic after all, or a topic the user no longer wants. Manager.
# Run it only after the user agreed.
#
# The reason goes on STDIN via a quoted heredoc:
#   sh drop-topic.sh <name> <<'TEAM_EOF'
#   ...why it was dropped...
#   TEAM_EOF
#
# Refuses a topic someone holds (its holder finishes it once the user says it is done, or the
# manager unassigns it first). The doc moves into archive/<when>-<name>/ with the reason, and
# no holder; any recorded worktree still on disk is listed for the user to decide about.
set -u

[ "$#" -eq 1 ] || { printf 'usage: drop-topic.sh <name>   (reason on stdin)\n' >&2; exit 1; }

name=$1
dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=drop-topic
. "$dir/../internal/topics.sh"
. "$internal/load-env.sh"

topic_valid_name "$name" || exit 1
doc=$(topic_doc "$name")
[ -f "$doc" ] || { printf 'drop-topic: no waiting topic "%s" (no doc at %s).\n' "$name" "$doc" >&2; exit 1; }
if owner=$(topic_owner "$name"); then
    printf 'drop-topic: topic "%s" is held by %s — only a waiting topic can be dropped.\n' "$name" "$owner" >&2
    exit 1
fi

reason=$(cat)

mkdir -p "$state/archive"
ts=$(date +%Y%m%dT%H%M%S)
target="$state/archive/$ts-$name"
while [ -e "$target" ]; do sleep 1; ts=$(date +%Y%m%dT%H%M%S); target="$state/archive/$ts-$name"; done
if [ -d "$state/topics/$name" ]; then
    mv "$state/topics/$name" "$target" || exit 1
else
    mkdir -p "$target"
fi
mv "$doc" "$target/topic.md" || exit 1
printf 'dropped while waiting: %s\n' "$reason" > "$target/result"

printf 'dropped topic "%s" — archived as %s-%s.\n' "$name" "$ts" "$name"
if [ -s "$target/worktrees" ]; then
    while IFS= read -r wt; do
        [ -n "$wt" ] && [ -d "${TEAM_REPO:-}/.worktrees/$wt" ] \
            && printf 'still on disk: worktree %s — ask the user what to do with it.\n' "$wt"
    done < "$target/worktrees"
fi
exit 0
