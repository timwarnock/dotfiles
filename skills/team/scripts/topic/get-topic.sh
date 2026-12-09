#!/bin/sh
# get-topic.sh — print the topic THIS member holds, or "idle". Manager or worker.
#
# Prints the topic's name, who started it, its doc path, the epic's notes (none in explore
# mode), its recorded worktrees, then the doc itself. Idempotent: run it at boot and again after any context reset to
# recover the topic. It also (re)sets this pane's status-line badge, which a reset of the
# pane leaves stale, and puts this pane back on the topic's Slack thread when the topic was
# on Slack and this pane is not (a pane that was killed and made again, a reboot).
set -u

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
prog=get-topic
. "$dir/../internal/topics.sh"

me=$(sh "$internal/whoami.sh") || exit 1

name=$(topic_held_by "$me") || {
    printf 'idle — you hold no topic. Talk with the user; when the user asks you for work, start a topic for it.\n'
    exit 0
}
origin=$(head -n 1 "$state/topics/$name/origin" 2>/dev/null)
doc=$(topic_doc "$name")
topic_own_pane && topic_badge "$TMUX_PANE" "$name" "${origin:-assigned}"
# slack/slack-on.sh and slack/slack-join.sh keep the topic's Slack thread in topics/<name>/slack.
if topic_own_pane && [ -s "$state/topics/$name/slack" ]; then
    python3 "$dir/../slack/slacksync.py" rejoin "$TMUX_PANE" "$state/topics/$name/slack" || true
fi

printf 'topic:     %s (%s)\n' "$name" "$(topic_origin_text "$origin")"
printf 'doc:       %s\n' "$doc"
for f in "$thoughts"/notes-*.md; do
    [ -e "$f" ] && printf 'notes:     %s (the larger context this topic belongs to; read it, never edit it)\n' "$f"
done
if [ -s "$state/topics/$name/worktrees" ]; then
    . "$internal/load-env.sh"
    while IFS= read -r wt; do
        [ -n "$wt" ] && printf 'worktree:  %s\n' "${TEAM_REPO:-?}/.worktrees/$wt"
    done < "$state/topics/$name/worktrees"
else
    printf 'worktrees: none yet\n'
fi
printf '\n'
cat "$doc" 2>/dev/null || printf 'get-topic: the topic doc is missing: %s — tell the user.\n' "$doc" >&2
