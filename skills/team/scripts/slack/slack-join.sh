#!/bin/sh
# slack-join.sh <link> — put THIS member's pane on a SHARED Slack thread. Manager or worker.
#
# Run it only when the user asks ("join this thread", "follow this thread") and gives the
# thread's link: the user opts in, never the member. A shared thread exists already, and
# other people and other agents read and write there. This pane follows it, and nothing is
# written to it unless the user asks. <link> is what Slack copies for the thread's first
# message ("Copy link"): https://<workspace>.slack.com/archives/<channel>/p<digits>. Give it
# in single quotes: the link of a reply holds a "?" and an "&".
#
# From then on a line that starts with "[Slack thread]" arrives in this pane when something
# new is written there: read it with slack-read.sh. Post only on the user's ask, with
# slack-post.sh or slack-upload.sh. It refuses a pane without a persona, a member that holds
# no topic, a pane that is on a Slack thread already (one pane, one thread: slack-off.sh
# first), and a thread that another pane carries (it says which pane).
#
# The thread outlives this pane, as with slack-on.sh: the link is also written to
# topics/<topic>/slack in the team's state folder, and topic/get-topic.sh puts the member
# that holds the topic back on the thread when it comes back in another pane.
#
# The work is done by slacksync.py beside this script; the comment at its top describes it.
set -u

[ "$#" -eq 1 ] || { printf "usage: slack-join.sh '<link of the thread>'\n" >&2; exit 1; }
[ -n "${TMUX_PANE:-}" ] || { printf 'slack-join: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sync="$dir/slacksync.py"
[ -f "$sync" ] || { printf 'slack-join: %s is missing\n' "$sync" >&2; exit 1; }

keep=
topic=$(tmux display-message -p -t "$TMUX_PANE" '#{@topic}' 2>/dev/null) || topic=
state=$(sh "$dir/../internal/state-dir.sh" 2>/dev/null) || state=
if [ -n "$topic" ] && [ -n "$state" ] && [ -d "$state/topics/$topic" ]; then
    keep="$state/topics/$topic/slack"
elif [ -n "$topic" ]; then
    printf 'slack-join: the state folder of topic "%s" was not found from this directory, so the pane will not be put back on the thread when it comes back. Run slack-join.sh again from the ticket worktree to keep it.\n' "$topic" >&2
fi

exec python3 "$sync" join "$TMUX_PANE" "$1" ${keep:+"$keep"}
