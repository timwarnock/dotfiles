#!/bin/sh
# slack-on.sh — put THIS member's pane on Slack. Manager or worker. Summary on stdin.
#
# Run it only when the user asks ("put this on Slack", "sync this with Slack"): the user
# opts in, never the member. It creates one Slack thread for this pane, titled
# "<status emoji> <Name> <directory>:<topic>", and posts the summary read from stdin —
# what the topic is and where things stand — as the thread's first message. From then on,
# what the user replies in the thread arrives in this pane starting with "[via Slack]", and
# your reply to such a message is posted to the thread. Replies to what the user types in
# the pane are not posted. The thread is in the user's own Slack DM, or in a shared channel
# when the sync is set up for one (TEAM_SLACK_VIA in ~/.claude/.env). It refuses a
# pane without a persona, a member that holds no topic (the thread belongs to the topic and
# is archived when the topic is finished), an empty summary, and a pane that follows a shared
# thread (slack-join.sh): one pane, one thread.
#
# The thread outlives this pane: the link is also written to topics/<topic>/slack in the
# team's state folder, and topic/get-topic.sh puts the member that holds the topic back on
# the thread when it comes back in another pane (a killed pane, a reboot). Run in a pane
# that is on Slack already, slack-on.sh writes that file and changes nothing else.
#
# The work is done by slacksync.py beside this script; the comment at its top describes it.
set -u

[ "$#" -eq 0 ] || { printf 'usage: slack-on.sh < summary\n' >&2; exit 1; }
[ -n "${TMUX_PANE:-}" ] || { printf 'slack-on: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sync="$dir/slacksync.py"
[ -f "$sync" ] || { printf 'slack-on: %s is missing\n' "$sync" >&2; exit 1; }

keep=
topic=$(tmux display-message -p -t "$TMUX_PANE" '#{@topic}' 2>/dev/null) || topic=
state=$(sh "$dir/../internal/state-dir.sh" 2>/dev/null) || state=
if [ -n "$topic" ] && [ -n "$state" ] && [ -d "$state/topics/$topic" ]; then
    keep="$state/topics/$topic/slack"
elif [ -n "$topic" ]; then
    printf 'slack-on: the state folder of topic "%s" was not found from this directory, so the thread will not outlive this pane. Run slack-on.sh again from the ticket worktree to keep it.\n' "$topic" >&2
fi

exec python3 "$sync" on "$TMUX_PANE" ${keep:+"$keep"}
