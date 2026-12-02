#!/bin/sh
# send-message.sh <to> <message...> — send a one-line message to another team member in
# THIS tmux window. Manager or worker.
#
# <to> is a member's name (e.g. Joe), a pane number, or `manager` (pane 0). The message is
# stamped with the sender, "[ <you> ] <message>", and lands in that pane as typed input; a
# member busy with a turn gets it as soon as the turn ends. Newlines are flattened to spaces
# — typed input would submit at the first one — so for anything long, write a file and send
# its path.
set -u

[ "$#" -ge 2 ] || { printf 'usage: send-message.sh <name|pane-number|manager> <message...>\n' >&2; exit 1; }
[ -n "${TMUX:-}" ] || { printf 'send-message: not inside tmux\n' >&2; exit 1; }

dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
internal="$dir/../internal"

to=$1
shift
[ "$to" = manager ] && to=0
me=$(sh "$internal/whoami.sh") || exit 1
msg=$(printf '%s' "$*" | tr '\n' ' ')

sh "$internal/tmux-send.sh" "$to" "[ $me ] $msg"
