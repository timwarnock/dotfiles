#!/bin/sh
# slack-post.sh (--ask <ts> | --terminal) — post to the SHARED Slack thread THIS pane
# follows. The text on stdin.
#
# Run it only when the user asks you to post there, and say which ask it was:
#   --terminal   the user asked in the terminal ("tell them that in the thread")
#   --ask <ts>   the user asked in the thread, in the message with that ts: one that
#                slack-read.sh labels "[<Name> may reply]". Any other message is refused.
# The text is posted as one reply that starts with your name in square brackets; the sync
# adds that. Everybody in the thread reads it, and it is posted as the user: no secret (a
# token, a password, a key), and nothing the user did not ask you to share.
#
# The work is done by slacksync.py beside this script; the comment at its top describes it.
set -u

case "$#:${1:-}" in
    1:--terminal|2:--ask) ;;
    *) printf 'usage: slack-post.sh (--ask <ts> | --terminal) < text\n' >&2; exit 1 ;;
esac
[ -n "${TMUX_PANE:-}" ] || { printf 'slack-post: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sync="$dir/slacksync.py"
[ -f "$sync" ] || { printf 'slack-post: %s is missing\n' "$sync" >&2; exit 1; }

exec python3 "$sync" post "$TMUX_PANE" "$@"
