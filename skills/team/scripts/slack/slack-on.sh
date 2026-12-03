#!/bin/sh
# slack-on.sh — put THIS member's pane on Slack. Manager or worker. Summary on stdin.
#
# Run it only when the user asks ("put this on Slack", "sync this with Slack"): the user
# opts in, never the member. It creates one Slack thread for this pane, titled
# "<status emoji> <Name> <directory> <topic> slack sync for @<the user>", and posts the summary read from stdin —
# what the topic is and where things stand — as the thread's first message. From then on,
# what the user replies in the thread arrives in this pane starting with "[via Slack]", and
# your reply to such a message is posted to the thread. Replies to what the user types in
# the pane are not posted. The thread is in the user's own Slack DM, or in a shared channel
# when the sync is set up for one (TEAM_SLACK_VIA in ~/.claude/.env). It refuses a
# pane without a persona, a member that holds no topic (the thread belongs to the topic and
# is archived when the topic is finished), and an empty summary.
#
# The work is done by slacksync.py beside this script; the comment at its top describes it.
set -u

[ "$#" -eq 0 ] || { printf 'usage: slack-on.sh < summary\n' >&2; exit 1; }
[ -n "${TMUX_PANE:-}" ] || { printf 'slack-on: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sync="$dir/slacksync.py"
[ -f "$sync" ] || { printf 'slack-on: %s is missing\n' "$sync" >&2; exit 1; }

exec python3 "$sync" on "$TMUX_PANE"
