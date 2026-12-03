#!/bin/sh
# finish-topic.sh — finish the topic THIS member holds: archive it, clear the badge, and tell
# the manager. Manager or worker. Run it ONLY after the user has said the topic is done —
# never on your own judgment.
#
# Your result goes on STDIN via a quoted heredoc, so it is injection-safe:
#   sh finish-topic.sh <<'TEAM_EOF'
#   ...what was delivered (PRs, decisions) and anything left open...
#   TEAM_EOF
#
# The topic's state and its doc move into archive/<when>-<name>/ (topic.md, owner, origin,
# worktrees, result) in one rename, so the topic leaves the open topics. A worker's finish
# pokes the manager (pane 0) with one line; the manager finishing its own topic pokes nobody,
# and neither does a worker in a window whose pane 0 carries no persona.
# Any recorded worktree still on disk is listed so the user can decide about it — merged ones
# are cleaned up by the manager's sync-main.sh.
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=finish-topic
. "$dir/../internal/topics.sh"
. "$internal/load-env.sh"

me=$(sh "$internal/whoami.sh") || exit 1
name=$(topic_held_by "$me") || { printf 'finish-topic: you hold no topic. Nothing to finish.\n' >&2; exit 1; }

result=$(cat)
doc=$(topic_doc "$name")
summary=$(topic_summary "$doc")
origin=$(head -n 1 "$state/topics/$name/origin" 2>/dev/null)

# Claim the topic into the archive. The rename is the single atomic step: a racing
# unassign-topic.sh (or a second finish) finds the topic gone.
mkdir -p "$state/archive"
ts=$(date +%Y%m%dT%H%M%S)
target="$state/archive/$ts-$name"
while [ -e "$target" ]; do sleep 1; ts=$(date +%Y%m%dT%H%M%S); target="$state/archive/$ts-$name"; done
mv "$state/topics/$name" "$target" 2>/dev/null \
    || { printf 'finish-topic: topic "%s" is no longer held (already finished or unassigned).\n' "$name" >&2; exit 1; }
mv "$doc" "$target/topic.md" 2>/dev/null \
    || printf 'finish-topic: the topic doc was missing (%s); archived without it.\n' "$doc" >&2
printf '%s\n' "$result" > "$target/result"

if topic_own_pane; then
    topic_unbadge "$TMUX_PANE"
    # Pane 0 is a manager only when it carries a persona. A window that tmux-mining-team did
    # not start can hold anything there (a shell, an unrelated session), and nothing may be
    # typed into that.
    manager=$(tmux list-panes -t "$TMUX_PANE" -F '#{pane_index} #{@persona}' 2>/dev/null \
        | awk '$1 == 0 { print $2 }')
    if ! topic_is_manager && [ -n "$manager" ]; then
        tag=""
        [ "$origin" = one-off ] && tag=" (one-off)"
        sh "$dir/../team/send-message.sh" manager "DONE$tag — topic $name: $summary" || true
    fi
fi

printf 'finished topic "%s" — archived as %s-%s. You are idle.\n' "$name" "$ts" "$name"
if [ -s "$target/worktrees" ]; then
    while IFS= read -r wt; do
        [ -n "$wt" ] && [ -d "${TEAM_REPO:-}/.worktrees/$wt" ] \
            && printf 'still on disk: worktree %s — tell the user; the manager cleans it up once its PR merges.\n' "$wt"
    done < "$target/worktrees"
fi
exit 0
