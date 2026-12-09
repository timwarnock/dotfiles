#!/bin/sh
# slack-upload.sh (--ask <ts> | --terminal) <file>... — attach files to one reply in the
# SHARED Slack thread THIS pane follows. The reply's text on stdin, a few lines at most.
#
# Run it only when the user asks you to share files there, on the same terms as
# slack-post.sh: --terminal when the user asked in the terminal, --ask <ts> when the user
# asked in the thread, in a message that slack-read.sh labels "[<Name> may reply]".
# Everybody in the thread can download the files, and they are shared as the user: no file
# that holds a secret (a token, a password, a key), and only the files the user asked for.
#
# The work is done by slacksync.py beside this script; the comment at its top describes it.
set -u

case "${1:-}" in
    --terminal) [ "$#" -ge 2 ] ;;
    --ask) [ "$#" -ge 3 ] ;;
    *) false ;;
esac || { printf 'usage: slack-upload.sh (--ask <ts> | --terminal) <file>... < text\n' >&2; exit 1; }
[ -n "${TMUX_PANE:-}" ] || { printf 'slack-upload: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
sync="$dir/slacksync.py"
[ -f "$sync" ] || { printf 'slack-upload: %s is missing\n' "$sync" >&2; exit 1; }

exec python3 "$sync" upload "$TMUX_PANE" "$@"
